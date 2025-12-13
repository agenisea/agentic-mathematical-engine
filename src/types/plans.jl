"""
Plan and planning-related type definitions.
"""

"""
Status of the overall plan.
"""
@enum PlanStatus begin
    PLANNING     # Still being constructed
    READY        # Ready to execute
    EXECUTING    # Currently executing
    COMPLETED    # All goals achieved
    FAILED       # Plan failed
    REPLANNING   # Being revised
end

"""
    Plan

Represents the agent's plan for solving a problem.
"""
mutable struct Plan
    id::UUID
    goals::Vector{Goal}
    execution_order::Vector{UUID}    # Order to execute goals
    current_index::Int               # Current position in execution_order
    status::PlanStatus
    revisions::Int                   # Number of times plan was revised
    max_revisions::Int

    function Plan(; max_revisions::Int=5)
        new(uuid4(), Goal[], UUID[], 0, PLANNING, 0, max_revisions)
    end
end

"""Add a goal to the plan."""
function add_goal!(plan::Plan, goal::Goal)
    push!(plan.goals, goal)
    push!(plan.execution_order, goal.id)
end

"""Insert a goal at a specific position (for replanning)."""
function insert_goal!(plan::Plan, goal::Goal, position::Int=plan.current_index+1)
    push!(plan.goals, goal)
    insert!(plan.execution_order, position, goal.id)
end

"""Get goal by ID."""
function get_goal(plan::Plan, id::UUID)::Union{Goal, Nothing}
    idx = findfirst(g -> g.id == id, plan.goals)
    idx === nothing ? nothing : plan.goals[idx]
end

"""Get the current goal being executed."""
function current_goal(plan::Plan)::Union{Goal, Nothing}
    if plan.current_index < 1 || plan.current_index > length(plan.execution_order)
        return nothing
    end
    get_goal(plan, plan.execution_order[plan.current_index])
end

"""Get the next goal to execute."""
function next_goal(plan::Plan)::Union{Goal, Nothing}
    completed = Set{UUID}(g.id for g in plan.goals if g.status == COMPLETED)

    for id in plan.execution_order
        goal = get_goal(plan, id)
        if goal !== nothing && can_start(goal, completed)
            return goal
        end
    end
    return nothing
end

"""Advance to the next goal."""
function advance!(plan::Plan)
    plan.current_index += 1
end

"""Check if plan is complete."""
function is_complete(plan::Plan)::Bool
    all(g.status in (COMPLETED, SKIPPED) for g in plan.goals)
end

"""Check if plan has failed."""
function has_failed(plan::Plan)::Bool
    any(g.status == FAILED for g in plan.goals)
end

"""Mark plan as ready for execution."""
function ready!(plan::Plan)
    plan.status = READY
    plan.current_index = 1
end

"""Start executing the plan."""
function start_execution!(plan::Plan)
    plan.status = EXECUTING
end

"""Mark plan as completed."""
function complete!(plan::Plan)
    plan.status = COMPLETED
end

"""Mark plan as failed."""
function fail!(plan::Plan)
    plan.status = FAILED
end

"""Begin replanning."""
function begin_replanning!(plan::Plan)
    if plan.revisions >= plan.max_revisions
        fail!(plan)
        return false
    end
    plan.status = REPLANNING
    plan.revisions += 1
    return true
end

"""Finish replanning."""
function finish_replanning!(plan::Plan)
    plan.status = EXECUTING
end

"""
    PlanningContext

Context for plan creation.
"""
struct PlanningContext
    intent::Intent
    available_tools::Vector{Symbol}
    constraints::Dict{Symbol, Any}
    preferences::Dict{Symbol, Any}
end
