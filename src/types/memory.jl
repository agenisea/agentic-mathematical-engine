"""
Working memory type definitions for the agent.
"""

"""
    VerifiedFact

A fact that has been verified during computation.
"""
struct VerifiedFact
    statement::String
    value::Any
    verification_method::Symbol
    confidence::Float64
    timestamp::DateTime
end

"""
    Assumption

An assumption made during problem solving.
"""
struct Assumption
    statement::String
    basis::String                    # Why this assumption was made
    can_be_verified::Bool
    verification_tool::Union{Symbol, Nothing}
end

"""
    DecisionPoint

A decision point for potential backtracking.
"""
struct DecisionPoint
    id::UUID
    description::String
    chosen_option::Any
    alternatives::Vector{Any}
    reasoning::String
    can_backtrack::Bool
end

"""
    IntermediateResult

An intermediate result stored during computation.
"""
struct IntermediateResult
    id::UUID
    goal_id::UUID
    key::Symbol
    value::Any
    timestamp::DateTime
    verified::Bool
end

"""
    WorkingMemory

The agent's working memory for current problem solving session.
"""
mutable struct WorkingMemory
    # Current focus
    current_goal::Union{Goal, Nothing}

    # Scratchpad for intermediate values
    scratchpad::Dict{Symbol, Any}

    # Results cache
    intermediate_results::Dict{UUID, Any}

    # Verification state
    verified_facts::Vector{VerifiedFact}
    assumptions::Vector{Assumption}

    # For backtracking
    decision_points::Vector{DecisionPoint}

    # Statistics
    tool_call_count::Int
    verification_count::Int
    backtrack_count::Int

    function WorkingMemory()
        new(
            nothing,
            Dict{Symbol, Any}(),
            Dict{UUID, Any}(),
            VerifiedFact[],
            Assumption[],
            DecisionPoint[],
            0, 0, 0
        )
    end
end

"""Store a value in the scratchpad."""
function remember!(mem::WorkingMemory, key::Symbol, value::Any; verified::Bool=false)
    mem.scratchpad[key] = value
    if verified
        push!(mem.verified_facts, VerifiedFact(
            string(key), value, :explicit, 1.0, now()
        ))
    end
end

"""Recall a value from the scratchpad."""
function recall(mem::WorkingMemory, key::Symbol; default=nothing)
    get(mem.scratchpad, key, default)
end

"""Check if a key exists in the scratchpad."""
function has_memory(mem::WorkingMemory, key::Symbol)::Bool
    haskey(mem.scratchpad, key)
end

"""Record an assumption."""
function assume!(mem::WorkingMemory, statement::String, basis::String;
                 can_verify::Bool=false, tool::Union{Symbol, Nothing}=nothing)
    push!(mem.assumptions, Assumption(statement, basis, can_verify, tool))
end

"""Record a decision point for potential backtracking."""
function record_decision!(mem::WorkingMemory, desc::String, chosen,
                          alternatives::Vector, reasoning::String;
                          can_backtrack::Bool=true)
    push!(mem.decision_points, DecisionPoint(
        uuid4(), desc, chosen, alternatives, reasoning, can_backtrack
    ))
end

"""Backtrack to previous decision point."""
function backtrack!(mem::WorkingMemory)
    if isempty(mem.decision_points)
        return nothing
    end

    # Find last backtrackable decision
    for i in length(mem.decision_points):-1:1
        decision = mem.decision_points[i]
        if decision.can_backtrack && !isempty(decision.alternatives)
            mem.backtrack_count += 1
            next_choice = popfirst!(mem.decision_points[i].alternatives)
            return (decision=decision, next_choice=next_choice, index=i)
        end
    end

    return nothing
end

"""Clear the scratchpad."""
function clear_scratchpad!(mem::WorkingMemory)
    empty!(mem.scratchpad)
end

"""Get all assumptions as strings."""
function get_assumptions(mem::WorkingMemory)::Vector{String}
    [a.statement for a in mem.assumptions]
end

"""Get all verified facts."""
function get_verified_facts(mem::WorkingMemory)::Vector{VerifiedFact}
    mem.verified_facts
end
