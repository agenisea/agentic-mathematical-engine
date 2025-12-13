"""
Goal and intent type definitions for the agentic engine.
"""

"""
Types of intents the agent can understand from natural language queries.
"""
@enum IntentType begin
    SYMBOLIC_MANIPULATION
    NUMERICAL_COMPUTATION
    TRAJECTORY_DESIGN
    STABILITY_ANALYSIS
    PHYSICS_SIMULATION
    OPTIMIZATION
    DERIVATION
    VERIFICATION
    EXPLANATION
    GENERAL
end

"""
Types of goals the agent can work toward.
"""
@enum GoalType begin
    COMPUTE      # Perform a calculation
    VERIFY       # Verify a result
    TRANSFORM    # Transform data between representations
    OPTIMIZE     # Find optimal parameters
    EXPLAIN      # Generate explanation
    CLARIFY      # Request clarification from user
end

"""
Status of a goal in the execution plan.
"""
@enum GoalStatus begin
    PENDING      # Not yet started
    IN_PROGRESS  # Currently being worked on
    COMPLETED    # Successfully finished
    FAILED       # Failed to complete
    BLOCKED      # Waiting on dependencies
    SKIPPED      # Skipped (e.g., optimization found shortcut)
end

"""
    Intent

Represents the parsed intent from a user query.
"""
struct Intent
    type::IntentType
    description::String
    entities::Dict{Symbol, Any}      # Extracted entities (bodies, values, etc.)
    constraints::Dict{Symbol, Any}   # Extracted constraints
    preferences::Dict{Symbol, Any}   # User preferences
    confidence::Float64              # Confidence in intent parsing
end

Intent(type::IntentType, description::String) = Intent(
    type, description,
    Dict{Symbol, Any}(), Dict{Symbol, Any}(), Dict{Symbol, Any}(),
    1.0
)

"""
    Goal

Represents a single goal in the agent's plan.
"""
mutable struct Goal
    id::UUID
    description::String
    type::GoalType
    dependencies::Vector{UUID}       # Goals that must complete first
    status::GoalStatus
    result::Union{Nothing, Any}
    error::Union{Nothing, String}
    attempts::Int
    max_attempts::Int

    function Goal(description::String, type::GoalType=COMPUTE;
                  dependencies::Vector{UUID}=UUID[], max_attempts::Int=3)
        new(uuid4(), description, type, dependencies, PENDING, nothing, nothing, 0, max_attempts)
    end
end

Goal(type::Symbol, description::String) = Goal(description,
    type == :compute ? COMPUTE :
    type == :verify ? VERIFY :
    type == :transform ? TRANSFORM :
    type == :optimize ? OPTIMIZE :
    type == :explain ? EXPLAIN :
    CLARIFY
)

"""Check if goal can be started (all dependencies completed)."""
function can_start(goal::Goal, completed_goals::Set{UUID})::Bool
    goal.status == PENDING && all(dep in completed_goals for dep in goal.dependencies)
end

"""Mark goal as in progress."""
function start!(goal::Goal)
    goal.status = IN_PROGRESS
    goal.attempts += 1
end

"""Mark goal as completed with result."""
function complete!(goal::Goal, result)
    goal.status = COMPLETED
    goal.result = result
end

"""Mark goal as failed with error."""
function fail!(goal::Goal, error::String)
    if goal.attempts >= goal.max_attempts
        goal.status = FAILED
    else
        goal.status = PENDING  # Can retry
    end
    goal.error = error
end

"""Mark goal as blocked."""
function block!(goal::Goal, reason::String)
    goal.status = BLOCKED
    goal.error = reason
end
