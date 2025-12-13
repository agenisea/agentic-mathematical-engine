"""
Base strategy interface and common functionality.
"""

"""
Abstract strategy type for problem-solving approaches.
"""
abstract type Strategy end

"""
    execute(strategy::Strategy, intent::Intent, ctx::AgentContext)

Execute a strategy to solve a problem.
Must be implemented by concrete strategy types.
"""
function execute(strategy::Strategy, intent::Intent, ctx::AgentContext)
    error("execute() not implemented for $(typeof(strategy))")
end

"""
    applicable(strategy::Strategy, intent::Intent) -> Bool

Check if a strategy is applicable to the given intent.
"""
function applicable(strategy::Strategy, intent::Intent)::Bool
    true  # Default: always applicable
end

"""
    confidence(strategy::Strategy, intent::Intent) -> Float64

Estimate confidence that this strategy will succeed.
"""
function confidence(strategy::Strategy, intent::Intent)::Float64
    0.5  # Default confidence
end

"""
    select_strategy(intent::Intent, ctx::AgentContext) -> Strategy

Select the most appropriate strategy for the intent.
"""
function select_strategy(intent::Intent, ctx::AgentContext)::Strategy
    if intent.type == TRAJECTORY_DESIGN
        return TrajectoryDesignStrategy()
    elseif intent.type == STABILITY_ANALYSIS
        return StabilityAnalysisStrategy()
    elseif intent.type == DERIVATION
        return DerivationStrategy()
    elseif intent.type == PHYSICS_SIMULATION
        return SimulationStrategy()
    elseif intent.type == OPTIMIZATION
        return OptimizationStrategy()
    else
        return GeneralStrategy()
    end
end

"""
General purpose fallback strategy.
"""
struct GeneralStrategy <: Strategy end

function execute(::GeneralStrategy, intent::Intent, ctx::AgentContext)
    # Execute goals sequentially
    for goal in ctx.current_plan.goals
        if goal.status == PENDING
            start!(goal)

            # Try to execute with available tools
            tools = select_tools_for_goal(goal, ctx)
            if !isempty(tools)
                result = execute_with_tool(first(tools), goal, ctx)
                complete!(goal, result)
            else
                complete!(goal, nothing)
            end
        end
    end

    return synthesize_results(ctx.current_plan, ctx)
end

"""
Strategy result container.
"""
struct StrategyResult
    success::Bool
    result::Any
    intermediate_results::Dict{Symbol, Any}
    verification_passed::Bool
    confidence::Float64
    reasoning::Vector{String}
end

StrategyResult(result) = StrategyResult(true, result, Dict{Symbol, Any}(), true, 0.9, String[])

"""Helper to record reasoning step."""
function add_reasoning!(result::StrategyResult, step::String)
    push!(result.reasoning, step)
end
