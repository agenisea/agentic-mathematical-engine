"""
System prompt loader and builder for LLM agents.
Loads prompts from markdown files and builds context-aware prompts.
"""

module Prompts

using JSON3

# Import types from parent module
using ..AgenticMathematicalEngine: AgentRole, IntentType, GoalType, GoalNode,
    INTERPRETER, PLANNER, EXECUTOR, VERIFIER, EXPLAINER

export load_system_prompt, build_interpreter_prompt, build_planner_prompt
export build_executor_prompt, build_verifier_prompt, build_explainer_prompt

# Cache for loaded prompts
const PROMPT_CACHE = Dict{AgentRole, String}()

"""
Get the prompts directory path.
"""
function prompts_dir()::String
    # Navigate from src/llm to src/prompts
    joinpath(dirname(dirname(@__FILE__)), "prompts")
end

"""
Load system prompt for an agent from markdown file.
"""
function load_system_prompt(agent::AgentRole)::String
    # Check cache first
    if haskey(PROMPT_CACHE, agent)
        return PROMPT_CACHE[agent]
    end

    filename = if agent == INTERPRETER
        "interpreter.md"
    elseif agent == PLANNER
        "planner.md"
    elseif agent == EXECUTOR
        "executor.md"
    elseif agent == VERIFIER
        "verifier.md"
    elseif agent == EXPLAINER
        "explainer.md"
    else
        error("Unknown agent role: $agent")
    end

    filepath = joinpath(prompts_dir(), filename)

    if !isfile(filepath)
        @warn "Prompt file not found, using default" filepath
        return default_prompt(agent)
    end

    content = read(filepath, String)
    PROMPT_CACHE[agent] = content
    return content
end

"""Default prompt if file not found."""
function default_prompt(agent::AgentRole)::String
    "You are $(agent). Output valid JSON only."
end

"""Clear prompt cache (for hot reloading)."""
function clear_cache!()
    empty!(PROMPT_CACHE)
end

#=============================================================================
  Context-Aware Prompt Builders
=============================================================================#

"""
Build interpreter prompt with query context.
"""
function build_interpreter_prompt(query::String; history::Vector{String}=String[])::String
    input = Dict(
        "query" => query,
        "history" => history,
        "domain_hints" => [
            "orbital_mechanics", "stability_analysis", "symbolic_math",
            "numerical_computation", "physics_simulation", "optimization"
        ]
    )

    return JSON3.write(input)
end

"""
Build planner prompt with intent and tool catalog.
"""
function build_planner_prompt(
    intent::Dict{Symbol, Any},
    tool_catalog::Vector{Dict{Symbol, Any}},
    knowledge::Dict{Symbol, Any};
    previous_failures::Vector{Dict{Symbol, Any}}=Dict{Symbol, Any}[]
)::String
    input = Dict(
        "intent" => intent,
        "tool_catalog" => tool_catalog,
        "knowledge" => knowledge,
        "previous_failures" => previous_failures
    )

    return JSON3.write(input)
end

"""
Build executor prompt with goal, tool, and memory.
"""
function build_executor_prompt(
    goal::Dict{Symbol, Any},
    tool_definition::Dict{Symbol, Any},
    memory::Dict{Symbol, Any},
    knowledge::Dict{Symbol, Any}
)::String
    input = Dict(
        "goal" => goal,
        "tool_definition" => tool_definition,
        "memory" => memory,
        "knowledge" => knowledge
    )

    return JSON3.write(input)
end

"""
Build verifier prompt with result and expected values.
"""
function build_verifier_prompt(
    goal::Dict{Symbol, Any},
    result::Dict{Symbol, Any},
    expected::Dict{Symbol, Any},
    physical_laws::Vector{String}
)::String
    input = Dict(
        "goal" => goal,
        "result" => result,
        "expected" => expected,
        "physical_laws" => physical_laws
    )

    return JSON3.write(input)
end

"""
Build explainer prompt with execution trace.
"""
function build_explainer_prompt(
    query::String,
    intent::Dict{Symbol, Any},
    execution_trace::Vector{Dict{Symbol, Any}},
    final_result::Dict{Symbol, Any},
    verification_summary::Dict{Symbol, Any};
    detail_level::Symbol=:standard
)::String
    input = Dict(
        "query" => query,
        "intent" => intent,
        "execution_trace" => execution_trace,
        "final_result" => final_result,
        "verification_summary" => verification_summary,
        "config" => Dict("detail_level" => string(detail_level))
    )

    return JSON3.write(input)
end

#=============================================================================
  Tool Catalog Builder
=============================================================================#

"""
Build tool catalog from tool registry for planner.
"""
function build_tool_catalog(tools::Vector)::Vector{Dict{Symbol, Any}}
    catalog = Dict{Symbol, Any}[]

    for tool in tools
        entry = Dict{Symbol, Any}(
            :name => tool.name,
            :domain => string(tool.domain),
            :description => tool.description,
            :parameters => [
                Dict(:name => p.name, :type => string(p.type), :required => p.required)
                for p in tool.parameters
            ],
            :preconditions => [string(p) for p in tool.preconditions],
            :typical_runtime => string(tool.typical_runtime)
        )
        push!(catalog, entry)
    end

    return catalog
end

"""
Build knowledge summary for planner.
"""
function build_knowledge_summary(
    bodies::Dict,
    constants::Dict,
    references::Dict
)::Dict{Symbol, Any}
    Dict{Symbol, Any}(
        :bodies => Dict(k => Dict(
            :radius => get(v, :radius, nothing),
            :mu => get(v, :mu, nothing),
            :sma => get(v, :sma, nothing)
        ) for (k, v) in bodies),
        :constants => constants,
        :reference_values => Dict(k => v[1] for (k, v) in references)
    )
end

end # module Prompts
