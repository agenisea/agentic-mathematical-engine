"""
Planning and problem decomposition.
"""

"""
    create_plan(intent::Intent, ctx::AgentContext) -> Plan

Create an execution plan for the given intent.
"""
function create_plan(intent::Intent, ctx::AgentContext)::Plan
    plan = Plan(max_revisions=ctx.config.max_plan_revisions)

    # Select planning strategy based on intent type
    goals = decompose_problem(intent, ctx)

    for goal in goals
        add_goal!(plan, goal)
    end

    # Add verification goal if not minimal
    if ctx.config.verification_level != :minimal && !isempty(goals)
        verification_goal = Goal("Verify results", VERIFY,
            dependencies=[goals[end].id])
        add_goal!(plan, verification_goal)
    end

    return plan
end

"""Decompose a problem into goals based on intent type."""
function decompose_problem(intent::Intent, ctx::AgentContext)::Vector{Goal}
    if intent.type == TRAJECTORY_DESIGN
        return plan_trajectory_design(intent, ctx)
    elseif intent.type == STABILITY_ANALYSIS
        return plan_stability_analysis(intent, ctx)
    elseif intent.type == SYMBOLIC_MANIPULATION
        return plan_symbolic_manipulation(intent, ctx)
    elseif intent.type == NUMERICAL_COMPUTATION
        return plan_numerical_computation(intent, ctx)
    elseif intent.type == PHYSICS_SIMULATION
        return plan_physics_simulation(intent, ctx)
    elseif intent.type == OPTIMIZATION
        return plan_optimization(intent, ctx)
    elseif intent.type == DERIVATION
        return plan_derivation(intent, ctx)
    else
        return plan_general(intent, ctx)
    end
end

"""Plan trajectory design problem."""
function plan_trajectory_design(intent::Intent, ctx::AgentContext)::Vector{Goal}
    goals = Goal[]

    # Extract bodies
    bodies = get(intent.entities, :bodies, [:earth, :mars])

    if length(bodies) >= 2
        departure = bodies[1]
        arrival = bodies[2]
    else
        departure = :earth
        arrival = :mars
    end

    # Goal 1: Get planetary data
    g1 = Goal("Get ephemeris for $departure and $arrival", COMPUTE)
    push!(goals, g1)

    # Goal 2: Compute transfer parameters
    g2 = Goal("Compute transfer orbit parameters", COMPUTE,
              dependencies=[g1.id])
    push!(goals, g2)

    # Goal 3: Compute delta-v budget
    g3 = Goal("Compute delta-v budget", COMPUTE,
              dependencies=[g2.id])
    push!(goals, g3)

    # Goal 4: Verify feasibility
    g4 = Goal("Verify mission feasibility", VERIFY,
              dependencies=[g3.id])
    push!(goals, g4)

    return goals
end

"""Plan stability analysis problem."""
function plan_stability_analysis(intent::Intent, ctx::AgentContext)::Vector{Goal}
    goals = Goal[]

    # Goal 1: Set up dynamical system
    g1 = Goal("Set up dynamical system equations", COMPUTE)
    push!(goals, g1)

    # Goal 2: Find equilibrium points
    g2 = Goal("Find equilibrium points", COMPUTE,
              dependencies=[g1.id])
    push!(goals, g2)

    # Goal 3: Linearize around equilibrium
    g3 = Goal("Compute Jacobian matrix", COMPUTE,
              dependencies=[g2.id])
    push!(goals, g3)

    # Goal 4: Eigenvalue analysis
    g4 = Goal("Compute eigenvalues", COMPUTE,
              dependencies=[g3.id])
    push!(goals, g4)

    # Goal 5: Interpret stability
    g5 = Goal("Determine stability type", COMPUTE,
              dependencies=[g4.id])
    push!(goals, g5)

    return goals
end

"""Plan symbolic manipulation problem."""
function plan_symbolic_manipulation(intent::Intent, ctx::AgentContext)::Vector{Goal}
    goals = Goal[]
    query_lower = lowercase(intent.description)

    if occursin("derivative", query_lower) || occursin("differentiate", query_lower)
        g1 = Goal("Parse expression", COMPUTE)
        push!(goals, g1)

        g2 = Goal("Compute derivative", COMPUTE, dependencies=[g1.id])
        push!(goals, g2)

        g3 = Goal("Simplify result", COMPUTE, dependencies=[g2.id])
        push!(goals, g3)

    elseif occursin("integrate", query_lower) || occursin("integral", query_lower)
        g1 = Goal("Parse expression", COMPUTE)
        push!(goals, g1)

        g2 = Goal("Compute integral", COMPUTE, dependencies=[g1.id])
        push!(goals, g2)

        g3 = Goal("Simplify result", COMPUTE, dependencies=[g2.id])
        push!(goals, g3)

    elseif occursin("solve", query_lower)
        g1 = Goal("Parse equation", COMPUTE)
        push!(goals, g1)

        g2 = Goal("Solve equation", COMPUTE, dependencies=[g1.id])
        push!(goals, g2)

        g3 = Goal("Verify solutions", VERIFY, dependencies=[g2.id])
        push!(goals, g3)

    else
        # Generic symbolic manipulation
        g1 = Goal("Parse expression", COMPUTE)
        push!(goals, g1)

        g2 = Goal("Apply transformations", COMPUTE, dependencies=[g1.id])
        push!(goals, g2)

        g3 = Goal("Simplify result", COMPUTE, dependencies=[g2.id])
        push!(goals, g3)
    end

    return goals
end

"""Plan numerical computation problem."""
function plan_numerical_computation(intent::Intent, ctx::AgentContext)::Vector{Goal}
    goals = Goal[]

    # Goal 1: Set up problem
    g1 = Goal("Set up numerical problem", COMPUTE)
    push!(goals, g1)

    # Goal 2: Select solver
    g2 = Goal("Select appropriate solver", COMPUTE,
              dependencies=[g1.id])
    push!(goals, g2)

    # Goal 3: Solve
    g3 = Goal("Execute numerical solution", COMPUTE,
              dependencies=[g2.id])
    push!(goals, g3)

    # Goal 4: Verify
    g4 = Goal("Verify numerical accuracy", VERIFY,
              dependencies=[g3.id])
    push!(goals, g4)

    return goals
end

"""Plan physics simulation problem."""
function plan_physics_simulation(intent::Intent, ctx::AgentContext)::Vector{Goal}
    goals = Goal[]

    # Goal 1: Identify physics
    g1 = Goal("Identify governing equations", COMPUTE)
    push!(goals, g1)

    # Goal 2: Set up boundary conditions
    g2 = Goal("Set up boundary/initial conditions", COMPUTE,
              dependencies=[g1.id])
    push!(goals, g2)

    # Goal 3: Discretize and solve
    g3 = Goal("Solve physics equations", COMPUTE,
              dependencies=[g2.id])
    push!(goals, g3)

    # Goal 4: Validate conservation
    g4 = Goal("Validate conservation laws", VERIFY,
              dependencies=[g3.id])
    push!(goals, g4)

    return goals
end

"""Plan optimization problem."""
function plan_optimization(intent::Intent, ctx::AgentContext)::Vector{Goal}
    goals = Goal[]

    # Goal 1: Define objective
    g1 = Goal("Define objective function", COMPUTE)
    push!(goals, g1)

    # Goal 2: Identify constraints
    g2 = Goal("Identify constraints", COMPUTE,
              dependencies=[g1.id])
    push!(goals, g2)

    # Goal 3: Select optimizer
    g3 = Goal("Select optimization method", COMPUTE,
              dependencies=[g2.id])
    push!(goals, g3)

    # Goal 4: Optimize
    g4 = Goal("Find optimal solution", COMPUTE,
              dependencies=[g3.id])
    push!(goals, g4)

    # Goal 5: Verify optimality
    g5 = Goal("Verify optimality conditions", VERIFY,
              dependencies=[g4.id])
    push!(goals, g5)

    return goals
end

"""Plan derivation problem."""
function plan_derivation(intent::Intent, ctx::AgentContext)::Vector{Goal}
    goals = Goal[]

    # Goal 1: Identify target
    g1 = Goal("Identify derivation target", COMPUTE)
    push!(goals, g1)

    # Goal 2: Plan derivation steps
    g2 = Goal("Plan derivation steps", COMPUTE,
              dependencies=[g1.id])
    push!(goals, g2)

    # Goal 3: Execute derivation
    g3 = Goal("Execute derivation", COMPUTE,
              dependencies=[g2.id])
    push!(goals, g3)

    # Goal 4: Verify result
    g4 = Goal("Verify derivation", VERIFY,
              dependencies=[g3.id])
    push!(goals, g4)

    return goals
end

"""Plan general problem (fallback)."""
function plan_general(intent::Intent, ctx::AgentContext)::Vector{Goal}
    goals = Goal[]

    # Single goal for simple queries
    g1 = Goal("Process query", COMPUTE)
    push!(goals, g1)

    return goals
end

"""Revise plan after failure."""
function revise_plan!(plan::Plan, ctx::AgentContext, feedback=nothing)::Bool
    # Find failed goal
    failed_goal = findfirst(g -> g.status == FAILED || g.status == BLOCKED, plan.goals)

    if failed_goal === nothing
        return false
    end

    goal = plan.goals[failed_goal]

    # Try alternative approach based on failure type
    if feedback !== nothing && !feedback.passed
        # Verification failure - try different method
        new_goal = Goal("Retry: $(goal.description) with alternative method", COMPUTE,
                        dependencies=goal.dependencies)
        insert_goal!(plan, new_goal, failed_goal + 1)
        goal.status = SKIPPED
        return true
    end

    # Generic retry
    if goal.attempts < goal.max_attempts
        goal.status = PENDING
        return true
    end

    return false
end
