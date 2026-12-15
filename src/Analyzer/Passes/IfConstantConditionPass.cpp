#include <Analyzer/Passes/IfConstantConditionPass.h>

#include <Functions/FunctionFactory.h>

#include <Analyzer/InDepthQueryTreeVisitor.h>
#include <Analyzer/AggregationUtils.h>
#include <Analyzer/ColumnNode.h>
#include <Analyzer/ConstantNode.h>
#include <Analyzer/FunctionNode.h>
#include <Analyzer/HashUtils.h>
#include <Analyzer/QueryNode.h>
#include <Analyzer/Utils.h>

#include <Core/Settings.h>

namespace DB
{

namespace Setting
{
    extern const SettingsBool enable_identifier_resolve_cache;
}

namespace
{

/// The planner tells GROUP BY keys apart by expression and by column source, not by the aliases in the expression.
/// A column is named after the unique alias of its source instead, so that comparing keys does not compare sources.
QueryTreeNodePtr cloneForComparison(const QueryTreeNodePtr & node)
{
    auto name_after_source = [](QueryTreeNodePtr & current)
    {
        const auto * column_node = current->as<ColumnNode>();
        if (!column_node)
            return;
        auto source = column_node->getColumnSourceOrNull();
        if (source && source->hasAlias())
            current = std::make_shared<ColumnNode>(
                NameAndTypePair{source->getAlias() + "." + column_node->getColumnName(), column_node->getColumnType()},
                QueryTreeNodeWeakPtr{});
    };

    auto result = node->clone();
    name_after_source(result);
    std::vector<IQueryTreeNode *> nodes{result.get()};
    while (!nodes.empty())
    {
        auto * current = nodes.back();
        nodes.pop_back();
        current->removeAlias();
        for (auto & child : current->getChildren())
        {
            if (!child || child->getNodeType() == QueryTreeNodeType::QUERY || child->getNodeType() == QueryTreeNodeType::UNION)
                continue;
            name_after_source(child);
            nodes.push_back(child.get());
        }
    }
    return result;
}

class IfConstantConditionVisitor : public InDepthQueryTreeVisitorWithContext<IfConstantConditionVisitor>
{
public:
    using Base = InDepthQueryTreeVisitorWithContext<IfConstantConditionVisitor>;
    using Base::Base;

    /// Statwolf 25.4 backport of #122512 and #129954. With the identifier resolve cache on, this is upstream's pass: fold
    /// after the arguments, so that a chain collapses in one visit and visiting a shared node again is a no-op; skip the
    /// expressions of a query whose folding would merge ROLLUP/CUBE/GROUPING SETS keys; fold the `group_by_use_nulls`
    /// Nullable copy of a key like the key; keep an `if` whose dropped branch has an aggregate function or `arrayJoin`.
    /// With the cache off (the default in this build) fold before the arguments without these guards, as 25.4 does,
    /// so that the default path stays exactly 25.4's (the guards also change the results of stock queries).
    void enterImpl(QueryTreeNodePtr & node)
    {
        if (!getSettings()[Setting::enable_identifier_resolve_cache])
        {
            fold(node, /*upstream_guards=*/ false);
            return;
        }

        if (const auto * query_node = node->as<QueryNode>())
            skip_query_folding.push_back(ifConstantConditionFoldingMergesGroupingKeys(*query_node, getContext()));
    }

    /// After the arguments, so that a chain collapses in one visit and visiting a shared node again is a no-op.
    void leaveImpl(QueryTreeNodePtr & node)
    {
        if (!getSettings()[Setting::enable_identifier_resolve_cache])
            return;

        if (node->getNodeType() == QueryTreeNodeType::QUERY)
        {
            skip_query_folding.pop_back();
            return;
        }

        if (!skip_query_folding.empty() && skip_query_folding.back())
            return;

        fold(node, /*upstream_guards=*/ true);
    }

private:
    static void fold(QueryTreeNodePtr & node, bool upstream_guards)
    {
        auto * function_node = node->as<FunctionNode>();
        if (!function_node || (function_node->getFunctionName() != "if" && function_node->getFunctionName() != "multiIf"))
            return;

        if (function_node->getArguments().getNodes().size() != 3)
            return;

        auto & first_argument = function_node->getArguments().getNodes()[0];
        const auto * first_argument_constant_node = first_argument->as<ConstantNode>();
        if (!first_argument_constant_node)
            return;

        const auto & condition_value = first_argument_constant_node->getValue();

        bool condition_boolean_value = false;

        if (condition_value.getType() == Field::Types::Int64)
            condition_boolean_value = static_cast<bool>(condition_value.safeGet<Int64>());
        else if (condition_value.getType() == Field::Types::UInt64)
            condition_boolean_value = static_cast<bool>(condition_value.safeGet<UInt64>());
        else
            return;

        const auto & arguments = function_node->getArguments().getNodes();
        QueryTreeNodePtr argument_node = arguments[condition_boolean_value ? 1 : 2];
        const auto & dropped_node = arguments[condition_boolean_value ? 2 : 1];

        /// Aggregate functions and `arrayJoin` decide the number of rows, so a branch with them must not be dropped.
        if (upstream_guards && (hasAggregateFunctionNodes(dropped_node) || hasFunctionNode(dropped_node, "arrayJoin")))
            return;

        if (node->getResultType()->equals(*argument_node->getResultType()))
        {
            node = argument_node;
            return;
        }

        if (!upstream_guards)
            return;

        /// A `group_by_use_nulls` copy of a GROUP BY key is the key made Nullable: fold it like the key and keep it Nullable.
        const auto argument_node_type = argument_node->getNodeType();
        const bool argument_can_be_nullable = argument_node_type == QueryTreeNodeType::COLUMN
            || (argument_node_type == QueryTreeNodeType::FUNCTION && argument_node->as<FunctionNode &>().isOrdinaryFunction());
        if (argument_can_be_nullable && function_node->getFunctionOrThrow()->getResultType()->equals(*argument_node->getResultType()))
        {
            auto nullable_argument_node = argument_node->clone();
            nullable_argument_node->convertToNullable();
            node = std::move(nullable_argument_node);
        }
    }

    /// Whether folding is skipped in the expressions of each enclosing query; nested queries decide for themselves.
    /// Used only with the identifier resolve cache on.
    std::vector<bool> skip_query_folding;
};

}

/// ROLLUP, CUBE and GROUPING SETS take their grouping sets from the distinct keys, so folding may make two keys
/// equal only if they are in the same grouping sets; a ROLLUP or CUBE key is told apart by its position.
bool ifConstantConditionFoldingMergesGroupingKeys(const QueryNode & query_node, const ContextPtr & context)
{
    if (!query_node.isGroupByWithRollup() && !query_node.isGroupByWithCube() && !query_node.isGroupByWithGroupingSets())
        return false;

    QueryTreeNodePtrWithHashMap<std::vector<size_t>> key_grouping_sets;
    auto add_key = [&](const QueryTreeNodePtr & key, size_t grouping_set)
    {
        auto & grouping_sets = key_grouping_sets[cloneForComparison(key)];
        if (grouping_sets.empty() || grouping_sets.back() != grouping_set)
            grouping_sets.push_back(grouping_set);
    };

    const auto & group_by_nodes = query_node.getGroupBy().getNodes();
    for (size_t i = 0; i < group_by_nodes.size(); ++i)
    {
        if (query_node.isGroupByWithGroupingSets())
        {
            for (const auto & key : group_by_nodes[i]->as<ListNode &>().getNodes())
                add_key(key, i);
        }
        else
        {
            add_key(group_by_nodes[i], i);
        }
    }

    QueryTreeNodePtrWithHashMap<const std::vector<size_t> *> folded_key_grouping_sets;
    for (const auto & [key, grouping_sets] : key_grouping_sets)
    {
        auto folded_key = key.node->clone();
        IfConstantConditionVisitor(context).visit(folded_key);
        auto [it, inserted] = folded_key_grouping_sets.emplace(std::move(folded_key), &grouping_sets);
        if (!inserted && *it->second != grouping_sets)
            return true;
    }

    return false;
}

void IfConstantConditionPass::run(QueryTreeNodePtr & query_tree_node, ContextPtr context)
{
    IfConstantConditionVisitor visitor(std::move(context));
    visitor.visit(query_tree_node);
}

}
