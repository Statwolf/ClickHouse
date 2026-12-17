#include <AggregateFunctions/AggregateFunctionSequenceMatch.h>

namespace DB
{

namespace
{

/// Appends the timestamps of the matched events (indices into the sorted events list) to `to`.
template <typename T, typename Data>
void insertMatchedTimestamps(const Data & data, const EventIndices & matched_events, IColumn & to)
{
    auto & data_to = assert_cast<ColumnVectorOrDecimal<T> &>(to).getData();
    for (const auto index : matched_events)
        data_to.push_back(static_cast<T>(data.events_list[index].first));
}

template <typename T, typename Data>
class AggregateFunctionSequenceMatch final : public AggregateFunctionSequenceBase<T, Data, AggregateFunctionSequenceMatch<T, Data>>
{
public:
    AggregateFunctionSequenceMatch(const DataTypes & arguments, const Array & params, const String & pattern_)
        : AggregateFunctionSequenceBase<T, Data, AggregateFunctionSequenceMatch<T, Data>>(arguments, params, pattern_, std::make_shared<DataTypeUInt8>()) {}

    using AggregateFunctionSequenceBase<T, Data, AggregateFunctionSequenceMatch<T, Data>>::AggregateFunctionSequenceBase;

    [[nodiscard]] String getName() const override { return "sequenceMatch"; }

    [[nodiscard]] bool allocatesMemoryInArena() const override { return false; }

    void insertResultInto(AggregateDataPtr __restrict place, IColumn & to, Arena *) const override
    {
        auto & output = assert_cast<ColumnUInt8 &>(to).getData();
        if ((this->conditions_in_pattern & this->data(place).conditions_met) != this->conditions_in_pattern)
        {
            output.push_back(false);
            return;
        }
        this->data(place).sort();

        const auto & data_ref = this->data(place);

        const auto events_begin = std::begin(data_ref.events_list);
        const auto events_end = std::end(data_ref.events_list);
        auto events_it = events_begin;

        bool match = (this->pattern_has_time ?
            (this->couldMatchDeterministicParts(events_begin, events_end) && this->backtrackingMatch(events_it, events_end)) :
            this->dfaMatch(events_it, events_end));
        output.push_back(match);
    }
};

/// Which chain sequenceMatchEvents* reports.
enum class SequenceEventsVariant : uint8_t
{
    Longest, /// sequenceMatchEvents
    First,
    Last,
};

template <typename T, typename Data, SequenceEventsVariant variant>
class AggregateFunctionSequenceMatchEventsImpl final
    : public AggregateFunctionSequenceBase<T, Data, AggregateFunctionSequenceMatchEventsImpl<T, Data, variant>>
{
    using Base = AggregateFunctionSequenceBase<T, Data, AggregateFunctionSequenceMatchEventsImpl<T, Data, variant>>;

public:
    AggregateFunctionSequenceMatchEventsImpl(const DataTypes & arguments, const Array & params, const String & pattern_)
        : Base(arguments, params, pattern_, std::make_shared<DataTypeArray>(arguments[0])) {}

    [[nodiscard]] String getName() const override
    {
        if constexpr (variant == SequenceEventsVariant::Longest)
            return "sequenceMatchEvents";
        else if constexpr (variant == SequenceEventsVariant::First)
            return "sequenceMatchEventsFirst";
        else
            return "sequenceMatchEventsLast";
    }

    [[nodiscard]] bool allocatesMemoryInArena() const override { return false; }

    void insertResultInto(AggregateDataPtr __restrict place, IColumn & to, Arena *) const override
    {
        this->data(place).sort();
        const auto & data_ref = this->data(place);

        const auto events_begin = std::begin(data_ref.events_list);
        const auto events_end = std::end(data_ref.events_list);
        auto events_it = events_begin;

        EventIndices matched_events;
        if constexpr (variant == SequenceEventsVariant::Longest)
            matched_events = this->backtrackingMatchEvents(events_it, events_end);
        else if constexpr (variant == SequenceEventsVariant::First)
            matched_events = this->backtrackingMatchEventsFirst(events_it, events_end);
        else
            matched_events = this->backtrackingMatchEventsLast(events_it, events_end);

        ColumnArray & arr_to = assert_cast<ColumnArray &>(to);
        insertMatchedTimestamps<T>(data_ref, matched_events, arr_to.getData());
        arr_to.getOffsets().push_back(arr_to.getOffsets().back() + matched_events.size());
    }
};

template <typename T, typename Data>
using AggregateFunctionSequenceMatchEvents = AggregateFunctionSequenceMatchEventsImpl<T, Data, SequenceEventsVariant::Longest>;
template <typename T, typename Data>
using AggregateFunctionSequenceMatchEventsFirst = AggregateFunctionSequenceMatchEventsImpl<T, Data, SequenceEventsVariant::First>;
template <typename T, typename Data>
using AggregateFunctionSequenceMatchEventsLast = AggregateFunctionSequenceMatchEventsImpl<T, Data, SequenceEventsVariant::Last>;

template <typename T, typename Data>
class AggregateFunctionSequenceMatchEventsAll final : public AggregateFunctionSequenceBase<T, Data, AggregateFunctionSequenceMatchEventsAll<T, Data>>
{
public:
    AggregateFunctionSequenceMatchEventsAll(const DataTypes & arguments, const Array & params, const String & pattern_)
        : AggregateFunctionSequenceBase<T, Data, AggregateFunctionSequenceMatchEventsAll<T, Data>>(
            arguments, params, pattern_,
            std::make_shared<DataTypeArray>(std::make_shared<DataTypeArray>(arguments[0]))) {}

    using AggregateFunctionSequenceBase<T, Data, AggregateFunctionSequenceMatchEventsAll<T, Data>>::AggregateFunctionSequenceBase;

    [[nodiscard]] String getName() const override { return "sequenceMatchEventsAll"; }

    [[nodiscard]] bool allocatesMemoryInArena() const override { return false; }

    void insertResultInto(AggregateDataPtr __restrict place, IColumn & to, Arena *) const override
    {
        this->data(place).sort();
        const auto & data_ref = this->data(place);

        const auto events_begin = std::begin(data_ref.events_list);
        const auto events_end = std::end(data_ref.events_list);
        auto events_it = events_begin;

        const auto all_matches = this->backtrackingMatchEventsAll(events_it, events_end);

        ColumnArray & arr_to = assert_cast<ColumnArray &>(to);
        ColumnArray & nested_arr = assert_cast<ColumnArray &>(arr_to.getData());
        for (const auto & match : all_matches)
        {
            insertMatchedTimestamps<T>(data_ref, match, nested_arr.getData());
            nested_arr.getOffsets().push_back(nested_arr.getOffsets().back() + match.size());
        }

        arr_to.getOffsets().push_back(arr_to.getOffsets().back() + all_matches.size());
    }
};

template <typename T, typename Data>
class AggregateFunctionSequenceCount final : public AggregateFunctionSequenceBase<T, Data, AggregateFunctionSequenceCount<T, Data>>
{
public:
    AggregateFunctionSequenceCount(const DataTypes & arguments, const Array & params, const String & pattern_)
        : AggregateFunctionSequenceBase<T, Data, AggregateFunctionSequenceCount<T, Data>>(arguments, params, pattern_, std::make_shared<DataTypeUInt64>()) {}

    using AggregateFunctionSequenceBase<T, Data, AggregateFunctionSequenceCount<T, Data>>::AggregateFunctionSequenceBase;

    [[nodiscard]] String getName() const override { return "sequenceCount"; }

    [[nodiscard]] bool allocatesMemoryInArena() const override { return false; }

    void insertResultInto(AggregateDataPtr __restrict place, IColumn & to, Arena *) const override
    {
        auto & output = assert_cast<ColumnUInt64 &>(to).getData();
        if ((this->conditions_in_pattern & this->data(place).conditions_met) != this->conditions_in_pattern)
        {
            output.push_back(0);
            return;
        }
        this->data(place).sort();
        output.push_back(count(place));
    }

private:
    UInt64 count(ConstAggregateDataPtr __restrict place) const
    {
        const auto & data_ref = this->data(place);

        const auto events_begin = std::begin(data_ref.events_list);
        const auto events_end = std::end(data_ref.events_list);
        auto events_it = events_begin;

        size_t count = 0;
        // check if there is a chance of matching the sequence at least once
        if (this->couldMatchDeterministicParts(events_begin, events_end))
        {
            /// One context for all the calls, so the memo of failed states is shared by them.
            auto context = this->makeBacktrackingContext(static_cast<size_t>(events_end - events_begin));
            while (events_it != events_end && this->backtrackingMatch(events_it, events_end, nullptr, &context))
                ++count;
        }

        return count;
    }
};


template <template <typename, typename> typename AggregateFunction, template <typename> typename Data>
AggregateFunctionPtr createAggregateFunctionSequenceBase(
    const std::string & name, const DataTypes & argument_types, const Array & params, const Settings *)
{
    if (params.size() != 1)
        throw Exception(ErrorCodes::NUMBER_OF_ARGUMENTS_DOESNT_MATCH, "Aggregate function {} requires exactly one parameter.",
            name);

    const auto arg_count = argument_types.size();

    if (arg_count < 3)
        throw Exception(ErrorCodes::TOO_FEW_ARGUMENTS_FOR_FUNCTION, "Aggregate function {} requires at least 3 arguments.",
            name);

    if (arg_count - 1 > max_events)
        throw Exception(ErrorCodes::TOO_MANY_ARGUMENTS_FOR_FUNCTION, "Aggregate function {} supports up to {} event arguments.", name, max_events);

    const auto * time_arg = argument_types.front().get();

    for (const auto i : collections::range(1, arg_count))
    {
        const auto * cond_arg = argument_types[i].get();
        if (!isUInt8(cond_arg))
            throw Exception(ErrorCodes::ILLEGAL_TYPE_OF_ARGUMENT,
                            "Illegal type {} of argument {} of aggregate function {}, must be UInt8",
                            cond_arg->getName(), toString(i + 1), name);
    }

    String pattern = params.front().safeGet<std::string>();

    AggregateFunctionPtr res(createWithUnsignedIntegerType<AggregateFunction, Data>(*argument_types[0], argument_types, params, pattern));
    if (res)
        return res;

    WhichDataType which(argument_types.front().get());
    if (which.isDateTime())
        return std::make_shared<AggregateFunction<DataTypeDateTime::FieldType, Data<DataTypeDateTime::FieldType>>>(argument_types, params, pattern);
    if (which.isDate())
        return std::make_shared<AggregateFunction<DataTypeDate::FieldType, Data<DataTypeDate::FieldType>>>(argument_types, params, pattern);
    /// `DateTime64` timestamps are stored and compared as signed ticks of the column's own scale, so events that
    /// share a second still order by their sub-second part. The `(?t...)` durations stay in seconds.
    if (which.isDateTime64())
        return std::make_shared<AggregateFunction<DataTypeDateTime64::FieldType, Data<Int64>>>(argument_types, params, pattern);

    throw Exception(ErrorCodes::ILLEGAL_TYPE_OF_ARGUMENT,
                    "Illegal type {} of first argument of aggregate function {}, must be Date, DateTime, DateTime64 or an unsigned integer",
                    time_arg->getName(), name);
}

}

void registerAggregateFunctionsSequenceMatchWithCapture(AggregateFunctionFactory & factory);

void registerAggregateFunctionsSequenceMatch(AggregateFunctionFactory & factory);
void registerAggregateFunctionsSequenceMatch(AggregateFunctionFactory & factory)
{
    factory.registerFunction("sequenceMatch", {createAggregateFunctionSequenceBase<AggregateFunctionSequenceMatch, AggregateFunctionSequenceMatchData>, {.description = R"DOC(Checks whether the sequence of events, ordered by the timestamp argument, contains a chain of events matching the given pattern.)DOC", .category = FunctionDocumentation::Category::AggregateFunction}});
    factory.registerFunction("sequenceCount", {createAggregateFunctionSequenceBase<AggregateFunctionSequenceCount, AggregateFunctionSequenceMatchData>, {.description = R"DOC(Counts the number of non-overlapping chains of events, ordered by the timestamp argument, that match the given pattern.)DOC", .category = FunctionDocumentation::Category::AggregateFunction}});
    factory.registerFunction("sequenceMatchEvents", {createAggregateFunctionSequenceBase<AggregateFunctionSequenceMatchEvents, AggregateFunctionSequenceMatchData>, {.description = R"DOC(A variant of sequenceMatch that returns information about the events that matched the given pattern.)DOC", .category = FunctionDocumentation::Category::AggregateFunction}});
    factory.registerFunction("sequenceMatchEventsFirst", {createAggregateFunctionSequenceBase<AggregateFunctionSequenceMatchEventsFirst, AggregateFunctionSequenceMatchData>, {.description = R"DOC(A variant of sequenceMatch that returns the timestamps of the first (chronologically) non-overlapping chain of events that matched the given pattern.)DOC", .category = FunctionDocumentation::Category::AggregateFunction}});
    factory.registerFunction("sequenceMatchEventsLast", {createAggregateFunctionSequenceBase<AggregateFunctionSequenceMatchEventsLast, AggregateFunctionSequenceMatchData>, {.description = R"DOC(A variant of sequenceMatch that returns the timestamps of the last (chronologically) non-overlapping chain of events that matched the given pattern.)DOC", .category = FunctionDocumentation::Category::AggregateFunction}});
    factory.registerFunction("sequenceMatchEventsAll", {createAggregateFunctionSequenceBase<AggregateFunctionSequenceMatchEventsAll, AggregateFunctionSequenceMatchData>, {.description = R"DOC(A variant of sequenceMatch that returns the timestamps of all non-overlapping chains of events that matched the given pattern.)DOC", .category = FunctionDocumentation::Category::AggregateFunction}});
    registerAggregateFunctionsSequenceMatchWithCapture(factory);
}

}
