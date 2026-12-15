#include <Analyzer/Passes/IfConstantConditionPass.h>

#include <Functions/FunctionFactory.h>

#include <Analyzer/InDepthQueryTreeVisitor.h>
#include <Analyzer/ConstantNode.h>
#include <Analyzer/FunctionNode.h>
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

class IfConstantConditionVisitor : public InDepthQueryTreeVisitorWithContext<IfConstantConditionVisitor>
{
public:
    using Base = InDepthQueryTreeVisitorWithContext<IfConstantConditionVisitor>;
    using Base::Base;

    /// Statwolf 25.4 backport of #122512 (partial): with the identifier resolve cache on, fold after the arguments
    /// (upstream), so that a chain collapses in one visit and visiting a shared node again is a no-op. With the cache
    /// off (the default in this build) fold before the arguments, as 25.4 does: the partial port lacks upstream's guard
    /// against merging ROLLUP/CUBE/GROUPING SETS keys (#117904), so the default path stays exactly 25.4's.
    void enterImpl(QueryTreeNodePtr & node)
    {
        if (!getSettings()[Setting::enable_identifier_resolve_cache])
            fold(node);
    }

    void leaveImpl(QueryTreeNodePtr & node)
    {
        if (getSettings()[Setting::enable_identifier_resolve_cache])
            fold(node);
    }

private:
    static void fold(QueryTreeNodePtr & node)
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

        QueryTreeNodePtr argument_node;
        if (condition_boolean_value)
            argument_node = function_node->getArguments().getNodes()[1];
        else
            argument_node = function_node->getArguments().getNodes()[2];

        if (node->getResultType()->equals(*argument_node->getResultType()))
            node = argument_node;
    }
};

}

void IfConstantConditionPass::run(QueryTreeNodePtr & query_tree_node, ContextPtr context)
{
    IfConstantConditionVisitor visitor(std::move(context));
    visitor.visit(query_tree_node);
}

}
