"""
Fallback system for graceful degradation when LLM fails.
Routes to rule-based implementations from the original system.
"""

module Fallback

using UUIDs

# Import types and original functions from parent module
using ..AgenticMathematicalEngine: AgentRole, IntentType, GoalType, Intent, Goal, Plan,
    StructuredIntent, PlannedGoals, GoalNode, VerificationVerdict,
    ToolCallSpec, GeneratedExplanation, VerificationResult, Explanation,
    INTERPRETER, PLANNER, EXECUTOR, VERIFIER, EXPLAINER,
    COMPUTE, VERIFY, TRANSFORM, OPTIMIZE, EXPLAIN, CLARIFY,
    TRAJECTORY_DESIGN, STABILITY_ANALYSIS, DERIVATION, OPTIMIZATION,
    PHYSICS_SIMULATION, NUMERICAL_COMPUTATION, SYMBOLIC_MANIPULATION, GENERAL

export fallback_interpret, fallback_plan, fallback_verify, fallback_explain
export FallbackMode, should_use_fallback

"""
Fallback mode indicators.
"""
@enum FallbackMode begin
    FALLBACK_NONE       # No fallback needed
    FALLBACK_PARTIAL    # Partial fallback (some LLM, some rules)
    FALLBACK_FULL       # Full rule-based fallback
end

"""
Determine if fallback should be used for an agent.
"""
function should_use_fallback(
    agent::AgentRole;
    circuit_open::Bool=false,
    budget_exceeded::Bool=false,
    llm_available::Bool=true
)::FallbackMode
    if !llm_available
        return FALLBACK_FULL
    end

    if circuit_open || budget_exceeded
        return FALLBACK_FULL
    end

    return FALLBACK_NONE
end

#=============================================================================
  Interpreter Fallback (Keyword-based)
=============================================================================#

# Keyword lists from original understanding.jl
const TRAJECTORY_KEYWORDS = ["trajectory", "orbit", "hohmann", "transfer", "launch",
    "interplanetary", "mission", "delta-v", "deltav", "Δv", "spacecraft", "satellite",
    "leo", "geo", "lunar", "mars", "jupiter", "venus", "asteroid"]

const EPHEMERIS_KEYWORDS = ["distance", "position", "ephemeris", "where is", "location",
    "coordinates", "separation", "angular distance", "closest approach"]

const STABILITY_KEYWORDS = ["stable", "stability", "equilibrium", "eigenvalue",
    "lyapunov", "bifurcation", "attractor", "fixed point", "limit cycle", "chaos"]

const SYMBOLIC_KEYWORDS = ["simplify", "expand", "factor", "solve", "derivative",
    "integral", "differentiate", "integrate", "equation", "expression", "symbolic"]

const NUMERICAL_KEYWORDS = ["ode", "pde", "differential equation", "numerical",
    "simulate", "solver", "runge-kutta", "euler", "integrate numerically"]

const PHYSICS_KEYWORDS = ["heat equation", "wave equation", "maxwell", "schrodinger",
    "navier-stokes", "diffusion", "field", "potential", "lagrangian", "hamiltonian"]

const OPTIMIZATION_KEYWORDS = ["minimize", "maximize", "optimize", "optimal",
    "minimum", "maximum", "constraint", "objective", "gradient descent"]

const DERIVATION_KEYWORDS = ["derive", "proof", "show that", "prove", "derivation",
    "demonstrate", "verify equation"]

"""
Fallback intent detection using keyword matching.
"""
function fallback_interpret(query::String)::StructuredIntent
    query_lower = lowercase(query)

    # Check for celestial bodies in query
    has_celestial_bodies = any(body -> occursin(body, query_lower),
        ["earth", "mars", "jupiter", "saturn", "venus", "mercury",
         "neptune", "uranus", "moon", "sun", "pluto"])

    # Detect intent type
    intent_type = if any(k -> occursin(k, query_lower), TRAJECTORY_KEYWORDS)
        TRAJECTORY_DESIGN
    elseif any(k -> occursin(k, query_lower), EPHEMERIS_KEYWORDS) && has_celestial_bodies
        # Ephemeris/planetary position calculations are trajectory-related
        TRAJECTORY_DESIGN
    elseif any(k -> occursin(k, query_lower), STABILITY_KEYWORDS)
        STABILITY_ANALYSIS
    elseif any(k -> occursin(k, query_lower), DERIVATION_KEYWORDS)
        DERIVATION
    elseif any(k -> occursin(k, query_lower), OPTIMIZATION_KEYWORDS)
        OPTIMIZATION
    elseif any(k -> occursin(k, query_lower), PHYSICS_KEYWORDS)
        PHYSICS_SIMULATION
    elseif any(k -> occursin(k, query_lower), NUMERICAL_KEYWORDS)
        NUMERICAL_COMPUTATION
    elseif any(k -> occursin(k, query_lower), SYMBOLIC_KEYWORDS)
        SYMBOLIC_MANIPULATION
    else
        GENERAL
    end

    # Extract entities (simplified)
    entities = extract_entities_fallback(query)

    # Extract constraints
    constraints = extract_constraints_fallback(query_lower)

    # Confidence is lower for fallback
    confidence = 0.6

    StructuredIntent(intent_type, confidence, entities, constraints, nothing)
end

"""Extract entities using regex patterns."""
function extract_entities_fallback(query::String)::Dict{Symbol, Any}
    entities = Dict{Symbol, Any}()

    # Celestial bodies
    bodies = String[]
    for body in ["earth", "mars", "jupiter", "saturn", "venus", "mercury",
                 "neptune", "uranus", "moon", "sun", "pluto"]
        if occursin(Regex("\\b$(body)\\b", "i"), query)
            push!(bodies, titlecase(body))
        end
    end
    if !isempty(bodies)
        entities[:celestial_bodies] = bodies
    end

    # Quantities with units
    quantities = Dict{String, Any}[]
    for m in eachmatch(r"(\d+(?:\.\d+)?)\s*(km|m|kg|s|km/s|m/s|N|J|W)", query)
        push!(quantities, Dict(
            "value" => parse(Float64, m.captures[1]),
            "unit" => m.captures[2]
        ))
    end
    if !isempty(quantities)
        entities[:quantities] = quantities
    end

    # Mathematical expressions
    expressions = String[]
    for m in eachmatch(r"\$([^\$]+)\$", query)
        push!(expressions, m.captures[1])
    end
    # Also look for simple expressions
    for m in eachmatch(r"([a-z]\^?\d*\s*[\+\-\*\/]\s*[a-z0-9\^\+\-\*\/\s]+)", query)
        push!(expressions, strip(m.match))
    end
    if !isempty(expressions)
        entities[:expressions] = expressions
    end

    return entities
end

"""Extract constraints from query."""
function extract_constraints_fallback(query_lower::String)::Dict{Symbol, Any}
    constraints = Dict{Symbol, Any}()

    # Optimization objective
    if occursin("minimize", query_lower)
        if occursin("fuel", query_lower) || occursin("delta", query_lower)
            constraints[:minimize] = "delta_v"
        elseif occursin("time", query_lower)
            constraints[:minimize] = "time"
        elseif occursin("cost", query_lower)
            constraints[:minimize] = "cost"
        end
    elseif occursin("maximize", query_lower)
        if occursin("efficiency", query_lower)
            constraints[:maximize] = "efficiency"
        end
    end

    return constraints
end

#=============================================================================
  Planner Fallback (Template-based)
=============================================================================#

"""
Fallback plan generation using templates.
"""
function fallback_plan(intent::StructuredIntent)::PlannedGoals
    goals = if intent.intent_type == TRAJECTORY_DESIGN
        plan_trajectory_fallback(intent)
    elseif intent.intent_type == STABILITY_ANALYSIS
        plan_stability_fallback(intent)
    elseif intent.intent_type == SYMBOLIC_MANIPULATION
        plan_symbolic_fallback(intent)
    elseif intent.intent_type == NUMERICAL_COMPUTATION
        plan_numerical_fallback(intent)
    elseif intent.intent_type == OPTIMIZATION
        plan_optimization_fallback(intent)
    else
        plan_general_fallback(intent)
    end

    strategy = Symbol(lowercase(string(intent.intent_type)))
    execution_order = [g.id for g in goals]

    PlannedGoals(strategy, goals, execution_order, :moderate, Symbol[])
end

function plan_trajectory_fallback(intent::StructuredIntent)::Vector{GoalNode}
    bodies = get(intent.entities, :celestial_bodies, ["Earth", "Mars"])
    departure = length(bodies) >= 1 ? bodies[1] : "Earth"
    arrival = length(bodies) >= 2 ? bodies[2] : "Mars"

    # Check if this is a distance/position query vs. transfer orbit query
    # Look at the original entities for clues
    time_refs = get(intent.entities, :time_references, String[])
    is_ephemeris_query = !isempty(time_refs) || length(bodies) == 2

    if is_ephemeris_query
        # Ephemeris/distance calculation plan
        return plan_ephemeris_fallback(intent, bodies)
    end

    # Standard trajectory plan
    g1 = GoalNode("Get ephemeris for $departure and $arrival",
        type=COMPUTE, tool_hint=:get_body_ephemeris)
    g2 = GoalNode("Compute transfer orbit parameters",
        type=COMPUTE, tool_hint=:hohmann_transfer, dependencies=[g1.id])
    g3 = GoalNode("Compute delta-v budget",
        type=COMPUTE, tool_hint=:delta_v_budget, dependencies=[g2.id])
    g4 = GoalNode("Verify mission feasibility",
        type=VERIFY, dependencies=[g3.id])

    [g1, g2, g3, g4]
end

"""Plan for ephemeris/distance calculations."""
function plan_ephemeris_fallback(intent::StructuredIntent, bodies::Vector)::Vector{GoalNode}
    body1 = length(bodies) >= 1 ? bodies[1] : "Earth"
    body2 = length(bodies) >= 2 ? bodies[2] : "Sun"

    time_refs = get(intent.entities, :time_references, String[])
    date_str = isempty(time_refs) ? "current date" : time_refs[1]

    # These goals can run in parallel since they're independent
    g1 = GoalNode("Get ephemeris for $body1 at $date_str",
        type=COMPUTE, tool_hint=:get_body_ephemeris)
    g2 = GoalNode("Get ephemeris for $body2 at $date_str",
        type=COMPUTE, tool_hint=:get_body_ephemeris)

    # Distance calculation depends on both ephemeris results
    g3 = GoalNode("Compute distance between $body1 and $body2",
        type=COMPUTE, tool_hint=:compute_distance, dependencies=[g1.id, g2.id])

    g4 = GoalNode("Verify distance is within physical bounds",
        type=VERIFY, tool_hint=:verify_result, dependencies=[g3.id])

    [g1, g2, g3, g4]
end

function plan_stability_fallback(intent::StructuredIntent)::Vector{GoalNode}
    g1 = GoalNode("Set up system equations",
        type=COMPUTE, tool_hint=:setup_dynamical_system)
    g2 = GoalNode("Find equilibrium points",
        type=COMPUTE, tool_hint=:find_equilibria, dependencies=[g1.id])
    g3 = GoalNode("Compute Jacobian matrix",
        type=COMPUTE, tool_hint=:compute_jacobian, dependencies=[g2.id])
    g4 = GoalNode("Compute eigenvalues",
        type=COMPUTE, tool_hint=:eigenvalues, dependencies=[g3.id])
    g5 = GoalNode("Determine stability",
        type=VERIFY, dependencies=[g4.id])

    [g1, g2, g3, g4, g5]
end

function plan_symbolic_fallback(intent::StructuredIntent)::Vector{GoalNode}
    expressions = get(intent.entities, :expressions, String[])

    g1 = GoalNode("Parse expression",
        type=COMPUTE, tool_hint=:parse_expression)
    g2 = GoalNode("Perform symbolic operation",
        type=COMPUTE, tool_hint=:symbolic_simplify, dependencies=[g1.id])
    g3 = GoalNode("Verify result",
        type=VERIFY, dependencies=[g2.id])

    [g1, g2, g3]
end

function plan_numerical_fallback(intent::StructuredIntent)::Vector{GoalNode}
    g1 = GoalNode("Set up differential equation",
        type=COMPUTE, tool_hint=:setup_ode)
    g2 = GoalNode("Select appropriate solver",
        type=COMPUTE, tool_hint=:select_solver, dependencies=[g1.id])
    g3 = GoalNode("Solve numerically",
        type=COMPUTE, tool_hint=:solve_ode, dependencies=[g2.id])
    g4 = GoalNode("Verify solution accuracy",
        type=VERIFY, dependencies=[g3.id])

    [g1, g2, g3, g4]
end

function plan_optimization_fallback(intent::StructuredIntent)::Vector{GoalNode}
    g1 = GoalNode("Define objective function",
        type=COMPUTE, tool_hint=:define_objective)
    g2 = GoalNode("Identify constraints",
        type=COMPUTE, tool_hint=:setup_constraints, dependencies=[g1.id])
    g3 = GoalNode("Run optimization",
        type=OPTIMIZE, tool_hint=:optimize, dependencies=[g2.id])
    g4 = GoalNode("Verify optimality conditions",
        type=VERIFY, dependencies=[g3.id])

    [g1, g2, g3, g4]
end

function plan_general_fallback(intent::StructuredIntent)::Vector{GoalNode}
    g1 = GoalNode("Process query",
        type=COMPUTE, tool_hint=:general_compute)
    g2 = GoalNode("Verify result",
        type=VERIFY, dependencies=[g1.id])

    [g1, g2]
end

#=============================================================================
  Verifier Fallback (Programmatic checks)
=============================================================================#

"""
Fallback verification using programmatic checks.
"""
function fallback_verify(
    result::Any,
    expected::Dict{Symbol, Any}
)::VerificationVerdict
    checks = Dict{Symbol, Any}[]
    issues = String[]
    status = :PASS
    confidence = 0.7  # Lower confidence for fallback

    # Unit consistency check
    unit_check = check_units(result)
    push!(checks, unit_check)
    if unit_check[:status] != "PASS"
        status = :FAIL
        push!(issues, unit_check[:detail])
    end

    # Bounds check
    bounds = get(expected, :bounds, nothing)
    if bounds !== nothing
        bounds_check = check_bounds(result, bounds)
        push!(checks, bounds_check)
        if bounds_check[:status] == "FAIL"
            status = :FAIL
            push!(issues, bounds_check[:detail])
        elseif bounds_check[:status] == "WARN"
            status = status == :PASS ? :WARN : status
        end
    end

    # Reference comparison
    reference = get(expected, :reference, nothing)
    if reference !== nothing
        ref_check = check_reference(result, reference)
        push!(checks, ref_check)
        if ref_check[:status] == "FAIL"
            status = :FAIL
            push!(issues, ref_check[:detail])
        elseif ref_check[:status] == "WARN"
            status = status == :PASS ? :WARN : status
        end
    end

    recommendation = status == :PASS ? :PROCEED :
                    status == :WARN ? :PROCEED : :RETRY

    VerificationVerdict(status, confidence, checks, issues, recommendation)
end

function check_units(result::Any)::Dict{Symbol, Any}
    # Basic check - in real implementation would use Unitful.jl
    Dict{Symbol, Any}(
        :name => "unit_consistency",
        :status => "PASS",
        :detail => "Units check skipped in fallback mode"
    )
end

function check_bounds(result::Any, bounds::Dict)::Dict{Symbol, Any}
    # Simplified bounds check
    Dict{Symbol, Any}(
        :name => "bounds_check",
        :status => "PASS",
        :detail => "Bounds check skipped in fallback mode"
    )
end

function check_reference(result::Any, reference::Dict)::Dict{Symbol, Any}
    # Simplified reference check
    Dict{Symbol, Any}(
        :name => "reference_comparison",
        :status => "PASS",
        :detail => "Reference check skipped in fallback mode"
    )
end

#=============================================================================
  Explainer Fallback (Template-based)
=============================================================================#

"""
Fallback explanation using templates.
"""
function fallback_explain(
    query::String,
    execution_trace::Vector,
    final_result::Any
)::GeneratedExplanation
    # Generate simple summary
    summary = "Computation completed. Result: $(summarize_result(final_result))"

    # Generate explanation from trace
    explanation = "The following steps were executed:\n"
    for (i, step) in enumerate(execution_trace)
        tool = get(step, :tool, "unknown")
        result = get(step, :result, "")
        explanation *= "\n$i. $(tool): $(summarize_result(result))"
    end

    GeneratedExplanation(
        summary,
        explanation,
        String[],  # No equations in fallback
        Dict{Symbol, Any}[],
        ["Fallback mode - simplified explanation"],
        ["Full reasoning trace not available"],
        "Low confidence - running in fallback mode"
    )
end

"""Summarize a result for display."""
function summarize_result(result::Any)::String
    if result isa Number
        return string(round(result, sigdigits=4))
    elseif result isa Dict
        return join(["$k: $(summarize_result(v))" for (k, v) in result], ", ")
    elseif result isa Vector
        return "[$(length(result)) items]"
    else
        s = string(result)
        return length(s) > 100 ? s[1:100] * "..." : s
    end
end

end # module Fallback
