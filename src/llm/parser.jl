"""
JSON response parser for LLM agent outputs.
Handles extraction of structured data from LLM responses.
"""

module ResponseParser

using JSON3
using UUIDs

# Import types from parent module
using ..AgenticMathematicalEngine: IntentType, GoalType,
    StructuredIntent, GoalNode, PlannedGoals, VerificationVerdict,
    ToolCallSpec, GeneratedExplanation,
    SYMBOLIC_MANIPULATION, NUMERICAL_COMPUTATION, TRAJECTORY_DESIGN,
    STABILITY_ANALYSIS, PHYSICS_SIMULATION, OPTIMIZATION, DERIVATION,
    VERIFICATION, EXPLANATION, GENERAL,
    COMPUTE, VERIFY, TRANSFORM, OPTIMIZE, EXPLAIN, CLARIFY

export parse_intent, parse_plan, parse_tool_call, parse_verdict, parse_explanation
export extract_json, ParseError

"""Custom error for parsing failures."""
struct ParseError <: Exception
    message::String
    raw_content::String
end

Base.showerror(io::IO, e::ParseError) = print(io, "ParseError: ", e.message)

#=============================================================================
  JSON Extraction
=============================================================================#

"""
Extract JSON object from LLM response text.
Handles markdown code blocks and bare JSON.
"""
function extract_json(text::String)::Union{Dict, Nothing}
    # Try to find JSON in code block first
    json_block_pattern = r"```(?:json)?\s*\n?([\s\S]*?)\n?```"
    m = match(json_block_pattern, text)

    json_str = if m !== nothing
        strip(m.captures[1])
    else
        # Try to find bare JSON object
        # Look for first { and last }
        start_idx = findfirst('{', text)
        end_idx = findlast('}', text)

        if start_idx !== nothing && end_idx !== nothing && end_idx > start_idx
            text[start_idx:end_idx]
        else
            return nothing
        end
    end

    try
        return JSON3.read(json_str, Dict)
    catch e
        return nothing
    end
end

"""
Extract JSON with multiple attempts and cleanup.
"""
function extract_json_robust(text::String)::Union{Dict, Nothing}
    # First try: direct extraction
    result = extract_json(text)
    result !== nothing && return result

    # Second try: clean up common issues
    cleaned = text
    # Remove thinking tags (DeepSeek-R1 specific)
    cleaned = replace(cleaned, r"<think>[\s\S]*?</think>" => "")
    # Remove markdown headers
    cleaned = replace(cleaned, r"^#+.*$"m => "")
    # Try again
    result = extract_json(cleaned)
    result !== nothing && return result

    # Third try: find JSON-like structure more aggressively
    # Match balanced braces
    depth = 0
    start_idx = nothing
    for (i, c) in enumerate(text)
        if c == '{'
            if depth == 0
                start_idx = i
            end
            depth += 1
        elseif c == '}'
            depth -= 1
            if depth == 0 && start_idx !== nothing
                try
                    return JSON3.read(text[start_idx:i], Dict)
                catch
                    start_idx = nothing
                end
            end
        end
    end

    return nothing
end

#=============================================================================
  Intent Parsing
=============================================================================#

"""Map string to IntentType enum."""
function string_to_intent_type(s::String)::IntentType
    upper = uppercase(s)
    if upper == "TRAJECTORY_DESIGN"
        return TRAJECTORY_DESIGN
    elseif upper == "STABILITY_ANALYSIS"
        return STABILITY_ANALYSIS
    elseif upper == "DERIVATION"
        return DERIVATION
    elseif upper == "OPTIMIZATION"
        return OPTIMIZATION
    elseif upper == "PHYSICS_SIMULATION"
        return PHYSICS_SIMULATION
    elseif upper == "NUMERICAL_COMPUTATION"
        return NUMERICAL_COMPUTATION
    elseif upper == "SYMBOLIC_MANIPULATION"
        return SYMBOLIC_MANIPULATION
    elseif upper == "VERIFICATION"
        return VERIFICATION
    elseif upper == "EXPLANATION"
        return EXPLANATION
    else
        return GENERAL
    end
end

"""
Parse Interpreter agent output into StructuredIntent.
"""
function parse_intent(response_text::String)::StructuredIntent
    json = extract_json_robust(response_text)

    if json === nothing
        throw(ParseError("Could not extract JSON from interpreter response", response_text))
    end

    intent_type = string_to_intent_type(get(json, "intent_type", "GENERAL"))
    confidence = Float64(get(json, "confidence", 0.5))

    # Parse entities
    entities_raw = get(json, "entities", Dict())
    entities = Dict{Symbol, Any}()
    for (k, v) in entities_raw
        entities[Symbol(k)] = v
    end

    # Parse constraints
    constraints_raw = get(json, "constraints", Dict())
    constraints = Dict{Symbol, Any}()
    for (k, v) in constraints_raw
        constraints[Symbol(k)] = v
    end

    clarification = get(json, "clarification_needed", nothing)

    return StructuredIntent(intent_type, confidence, entities, constraints, clarification)
end

#=============================================================================
  Plan Parsing
=============================================================================#

"""Map string to GoalType enum."""
function string_to_goal_type(s::String)::GoalType
    upper = uppercase(s)
    if upper == "COMPUTE"
        return COMPUTE
    elseif upper == "VERIFY"
        return VERIFY
    elseif upper == "TRANSFORM"
        return TRANSFORM
    elseif upper == "OPTIMIZE"
        return OPTIMIZE
    elseif upper == "EXPLAIN"
        return EXPLAIN
    elseif upper == "CLARIFY"
        return CLARIFY
    else
        return COMPUTE
    end
end

"""
Parse Planner agent output into PlannedGoals.
"""
function parse_plan(response_text::String)::PlannedGoals
    json = extract_json_robust(response_text)

    if json === nothing
        throw(ParseError("Could not extract JSON from planner response", response_text))
    end

    strategy = Symbol(get(json, "strategy", "general"))

    # Parse goals
    goals_raw = get(json, "goals", [])
    goals = GoalNode[]
    id_map = Dict{String, UUID}()  # Map string IDs to UUIDs

    # First pass: create goals and map IDs
    for g in goals_raw
        id_str = get(g, "id", string(uuid4()))
        goal_id = uuid4()
        id_map[id_str] = goal_id

        goal = GoalNode(
            goal_id,
            get(g, "description", ""),
            string_to_goal_type(get(g, "type", "COMPUTE")),
            haskey(g, "tool_hint") && g["tool_hint"] !== nothing ? Symbol(g["tool_hint"]) : nothing,
            UUID[],  # Dependencies filled in second pass
            Symbol[Symbol(o) for o in get(g, "expected_outputs", [])],
            haskey(g, "verification") && g["verification"] !== nothing ? Symbol(g["verification"]) : nothing
        )
        push!(goals, goal)
    end

    # Second pass: resolve dependencies
    for (i, g) in enumerate(goals_raw)
        deps_raw = get(g, "dependencies", [])
        for dep_str in deps_raw
            if haskey(id_map, dep_str)
                push!(goals[i].dependencies, id_map[dep_str])
            end
        end
    end

    # Parse execution order
    order_raw = get(json, "execution_order", [])
    execution_order = UUID[]
    for id_str in order_raw
        if haskey(id_map, id_str)
            push!(execution_order, id_map[id_str])
        end
    end

    # If no execution order, use goal order
    if isempty(execution_order)
        execution_order = [g.id for g in goals]
    end

    complexity = Symbol(get(json, "estimated_complexity", "moderate"))
    alternatives = Symbol[Symbol(s) for s in get(json, "alternative_strategies", [])]

    return PlannedGoals(strategy, goals, execution_order, complexity, alternatives)
end

#=============================================================================
  Tool Call Parsing
=============================================================================#

"""
Parse Executor agent output into ToolCallSpec.
"""
function parse_tool_call(response_text::String)::ToolCallSpec
    json = extract_json_robust(response_text)

    if json === nothing
        throw(ParseError("Could not extract JSON from executor response", response_text))
    end

    tool_call = get(json, "tool_call", json)  # Might be nested or flat

    tool = Symbol(get(tool_call, "tool", "unknown"))

    # Parse parameters
    params_raw = get(tool_call, "parameters", Dict())
    parameters = Dict{Symbol, Any}()
    for (k, v) in params_raw
        parameters[Symbol(k)] = v
    end

    # Parse precondition results
    precond_raw = get(json, "precondition_check", Dict())
    preconditions = Dict{String, Bool}()
    for (k, v) in precond_raw
        preconditions[string(k)] = Bool(v)
    end

    reasoning = get(json, "reasoning", "")

    return ToolCallSpec(tool, parameters, preconditions, reasoning)
end

#=============================================================================
  Verdict Parsing
=============================================================================#

"""
Parse Verifier agent output into VerificationVerdict.
"""
function parse_verdict(response_text::String)::VerificationVerdict
    json = extract_json_robust(response_text)

    if json === nothing
        throw(ParseError("Could not extract JSON from verifier response", response_text))
    end

    status = Symbol(uppercase(get(json, "status", "FAIL")))
    confidence = Float64(get(json, "confidence", 0.5))

    # Parse checks
    checks_raw = get(json, "checks", [])
    checks = Dict{Symbol, Any}[]
    for c in checks_raw
        check = Dict{Symbol, Any}()
        for (k, v) in c
            check[Symbol(k)] = v
        end
        push!(checks, check)
    end

    issues = String[string(i) for i in get(json, "issues", [])]
    recommendation = Symbol(uppercase(get(json, "recommendation", "PROCEED")))

    return VerificationVerdict(status, confidence, checks, issues, recommendation)
end

#=============================================================================
  Explanation Parsing
=============================================================================#

"""
Parse Explainer agent output into GeneratedExplanation.
"""
function parse_explanation(response_text::String)::GeneratedExplanation
    json = extract_json_robust(response_text)

    if json === nothing
        # For explanation, we can be more lenient and use the raw text
        return GeneratedExplanation(
            response_text,  # Use full response as summary
            "",
            String[],
            Dict{Symbol, Any}[],
            String[],
            String[],
            ""
        )
    end

    summary = get(json, "summary", "")
    explanation = get(json, "explanation", "")
    equations = String[string(e) for e in get(json, "equations", [])]

    # Parse key results
    results_raw = get(json, "key_results", [])
    key_results = Dict{Symbol, Any}[]
    for r in results_raw
        result = Dict{Symbol, Any}()
        for (k, v) in r
            result[Symbol(k)] = v
        end
        push!(key_results, result)
    end

    assumptions = String[string(a) for a in get(json, "assumptions", [])]
    limitations = String[string(l) for l in get(json, "limitations", [])]
    confidence_note = get(json, "confidence_note", "")

    return GeneratedExplanation(
        summary, explanation, equations, key_results,
        assumptions, limitations, confidence_note
    )
end

#=============================================================================
  Utility Functions
=============================================================================#

"""
Try to parse response, return nothing on failure instead of throwing.
"""
function try_parse_intent(response_text::String)::Union{StructuredIntent, Nothing}
    try
        return parse_intent(response_text)
    catch
        return nothing
    end
end

function try_parse_plan(response_text::String)::Union{PlannedGoals, Nothing}
    try
        return parse_plan(response_text)
    catch
        return nothing
    end
end

function try_parse_tool_call(response_text::String)::Union{ToolCallSpec, Nothing}
    try
        return parse_tool_call(response_text)
    catch
        return nothing
    end
end

function try_parse_verdict(response_text::String)::Union{VerificationVerdict, Nothing}
    try
        return parse_verdict(response_text)
    catch
        return nothing
    end
end

end # module ResponseParser
