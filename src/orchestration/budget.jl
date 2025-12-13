"""
Token budget management for the LLM pipeline.
Tracks token usage per agent and enforces limits.
"""

module Budget

using Base.Threads: Atomic, atomic_add!

# Import types from parent module
using ..AgenticMathematicalEngine: AgentRole, EventType, BUDGET_WARNING, BUDGET_EXCEEDED,
    INTERPRETER, PLANNER, EXECUTOR, VERIFIER, EXPLAINER,
    EventChannel, emit!, PipelineEvent

export TokenBudget, can_spend, spend!, remaining, reset!
export BudgetExceededError

"""Custom error for budget exceeded."""
struct BudgetExceededError <: Exception
    agent::AgentRole
    requested::Int
    remaining::Int
end

Base.showerror(io::IO, e::BudgetExceededError) =
    print(io, "BudgetExceededError: $(e.agent) requested $(e.requested) tokens but only $(e.remaining) remaining")

"""
    TokenBudget

Manages token budget across agents in the pipeline.
"""
mutable struct TokenBudget
    # Total budget
    total_budget::Int
    total_used::Atomic{Int}

    # Per-agent budgets and usage
    agent_budgets::Dict{AgentRole, Int}
    agent_used::Dict{AgentRole, Atomic{Int}}

    # Soft limit triggers warning
    soft_limit_ratio::Float64
    soft_limit_warned::Atomic{Bool}

    # Event bus for notifications
    event_bus::Union{EventChannel, Nothing}

    function TokenBudget(;
        total_budget::Int=131072,
        interpreter_budget::Int=16384,
        planner_budget::Int=32768,
        executor_budget::Int=16384,
        verifier_budget::Int=8192,
        explainer_budget::Int=32768,
        soft_limit_ratio::Float64=0.85,
        event_bus::Union{EventChannel, Nothing}=nothing
    )
        agent_budgets = Dict{AgentRole, Int}(
            INTERPRETER => interpreter_budget,
            PLANNER => planner_budget,
            EXECUTOR => executor_budget,
            VERIFIER => verifier_budget,
            EXPLAINER => explainer_budget
        )

        agent_used = Dict{AgentRole, Atomic{Int}}(
            INTERPRETER => Atomic{Int}(0),
            PLANNER => Atomic{Int}(0),
            EXECUTOR => Atomic{Int}(0),
            VERIFIER => Atomic{Int}(0),
            EXPLAINER => Atomic{Int}(0)
        )

        new(
            total_budget,
            Atomic{Int}(0),
            agent_budgets,
            agent_used,
            soft_limit_ratio,
            Atomic{Bool}(false),
            event_bus
        )
    end
end

"""Get remaining budget for total or specific agent."""
function remaining(budget::TokenBudget)::Int
    budget.total_budget - budget.total_used[]
end

function remaining(budget::TokenBudget, agent::AgentRole)::Int
    agent_remaining = budget.agent_budgets[agent] - budget.agent_used[agent][]
    total_remaining = remaining(budget)
    min(agent_remaining, total_remaining)
end

"""Check if we can spend tokens."""
function can_spend(budget::TokenBudget, tokens::Int)::Bool
    remaining(budget) >= tokens
end

function can_spend(budget::TokenBudget, agent::AgentRole, tokens::Int)::Bool
    remaining(budget, agent) >= tokens
end

"""
Spend tokens from budget.
Returns true if successful, false if would exceed budget.
"""
function spend!(budget::TokenBudget, agent::AgentRole, tokens::Int; force::Bool=false)::Bool
    if tokens <= 0
        return true
    end

    # Check agent budget
    agent_remaining = budget.agent_budgets[agent] - budget.agent_used[agent][]
    total_remaining = remaining(budget)

    if !force && (tokens > agent_remaining || tokens > total_remaining)
        # Emit exceeded event
        if budget.event_bus !== nothing
            emit!(budget.event_bus, PipelineEvent(
                BUDGET_EXCEEDED,
                agent=agent,
                data=Dict{Symbol, Any}(
                    :requested => tokens,
                    :agent_remaining => agent_remaining,
                    :total_remaining => total_remaining
                ),
                message="Budget exceeded for $(agent)"
            ))
        end
        return false
    end

    # Spend tokens
    atomic_add!(budget.agent_used[agent], tokens)
    atomic_add!(budget.total_used, tokens)

    # Check soft limit warning
    used_ratio = budget.total_used[] / budget.total_budget
    if used_ratio >= budget.soft_limit_ratio && !budget.soft_limit_warned[]
        budget.soft_limit_warned[] = true
        if budget.event_bus !== nothing
            emit!(budget.event_bus, PipelineEvent(
                BUDGET_WARNING,
                data=Dict{Symbol, Any}(
                    :used => budget.total_used[],
                    :total => budget.total_budget,
                    :ratio => used_ratio
                ),
                message="Token budget at $(round(used_ratio * 100, digits=1))%"
            ))
        end
    end

    return true
end

"""Reset budget (for new pipeline run)."""
function reset!(budget::TokenBudget)
    budget.total_used[] = 0
    budget.soft_limit_warned[] = false
    for agent in keys(budget.agent_used)
        budget.agent_used[agent][] = 0
    end
end

"""Get usage statistics."""
function usage_stats(budget::TokenBudget)::Dict{Symbol, Any}
    Dict{Symbol, Any}(
        :total_budget => budget.total_budget,
        :total_used => budget.total_used[],
        :total_remaining => remaining(budget),
        :usage_ratio => budget.total_used[] / budget.total_budget,
        :per_agent => Dict(
            agent => Dict(
                :budget => budget.agent_budgets[agent],
                :used => budget.agent_used[agent][],
                :remaining => remaining(budget, agent)
            )
            for agent in keys(budget.agent_budgets)
        )
    )
end

"""
Estimate if we have enough budget for remaining pipeline.
"""
function estimate_remaining_needs(
    budget::TokenBudget,
    remaining_agents::Vector{AgentRole}
)::Tuple{Bool, Int}
    estimated_need = sum(
        budget.agent_budgets[agent] ÷ 2  # Estimate half budget per remaining agent
        for agent in remaining_agents
    )

    has_enough = remaining(budget) >= estimated_need
    return (has_enough, estimated_need)
end

"""
Reduce budgets proportionally when running low.
Used for graceful degradation.
"""
function reduce_budgets!(budget::TokenBudget, factor::Float64)
    for agent in keys(budget.agent_budgets)
        budget.agent_budgets[agent] = max(256, round(Int, budget.agent_budgets[agent] * factor))
    end
end

end # module Budget
