"""
Tool-related type definitions.
"""

"""
Mathematical domain for tools.
"""
@enum ToolDomain begin
    SYMBOLIC
    NUMERICAL
    TENSOR
    COORDINATE
    PROPULSION
    MATRIX
    PHYSICS
    VERIFICATION
end

"""
Typical runtime category for tools.
"""
@enum RuntimeCategory begin
    INSTANT      # < 1ms
    FAST         # < 100ms
    MODERATE     # < 10s
    SLOW         # > 10s
end

"""
    ParameterDef

Definition of a tool parameter.
"""
struct ParameterDef
    name::Symbol
    type::Type
    required::Bool
    description::String
    constraints::Vector{Function}    # Validation functions
    default::Any                     # Default value if not required
end

ParameterDef(name::Symbol, type::Type, required::Bool, description::String) =
    ParameterDef(name, type, required, description, Function[], nothing)

ParameterDef(name::Symbol, type::Type, required::Bool, description::String, constraints::Vector{Function}) =
    ParameterDef(name, type, required, description, constraints, nothing)

"""
    ReturnDef

Definition of a tool's return value.
"""
struct ReturnDef
    type::Type
    description::String
end

"""
    ToolDefinition

Complete definition of a mathematical tool.
"""
struct ToolDefinition
    name::Symbol
    description::String
    domain::ToolDomain

    # Input/output schema
    parameters::Vector{ParameterDef}
    returns::ReturnDef

    # Constraints
    preconditions::Vector{Function}
    postconditions::Vector{Function}

    # Metadata
    typical_runtime::RuntimeCategory
    can_fail::Bool
    produces_intermediate::Bool

    # Implementation
    implementation::Function
end

"""
    ToolInvocation

Record of a tool invocation.
"""
struct ToolInvocation
    id::UUID
    tool::Symbol
    operation::Symbol
    inputs::Dict{Symbol, Any}
    output::Any
    execution_time_ms::Int
    success::Bool
    error::Union{Nothing, String}
    timestamp::DateTime
end

ToolInvocation(tool::Symbol, inputs::Dict{Symbol, Any}, output, time_ms::Int, success::Bool) =
    ToolInvocation(uuid4(), tool, tool, inputs, output, time_ms, success, nothing, now())

ToolInvocation(tool::Symbol, inputs::Dict{Symbol, Any}, error::String) =
    ToolInvocation(uuid4(), tool, tool, inputs, nothing, 0, false, error, now())

"""Check if a tool invocation succeeded."""
is_success(inv::ToolInvocation) = inv.success

"""Get the result of a successful invocation."""
function get_result(inv::ToolInvocation)
    inv.success ? inv.output : error("Tool invocation failed: $(inv.error)")
end

"""
    ToolRegistry

Registry of available tools.
"""
mutable struct ToolRegistry
    tools::Dict{Symbol, ToolDefinition}
    domain_index::Dict{ToolDomain, Vector{Symbol}}
end

ToolRegistry() = ToolRegistry(
    Dict{Symbol, ToolDefinition}(),
    Dict{ToolDomain, Vector{Symbol}}()
)

"""Register a tool in the registry."""
function register!(registry::ToolRegistry, tool::ToolDefinition)
    registry.tools[tool.name] = tool

    if !haskey(registry.domain_index, tool.domain)
        registry.domain_index[tool.domain] = Symbol[]
    end
    push!(registry.domain_index[tool.domain], tool.name)
end

"""Get a tool by name."""
function get_tool(registry::ToolRegistry, name::Symbol)::Union{ToolDefinition, Nothing}
    get(registry.tools, name, nothing)
end

"""Get all tools in a domain."""
function get_tools_by_domain(registry::ToolRegistry, domain::ToolDomain)::Vector{ToolDefinition}
    names = get(registry.domain_index, domain, Symbol[])
    [registry.tools[n] for n in names]
end

"""List all available tool names."""
function list_tools(registry::ToolRegistry)::Vector{Symbol}
    collect(keys(registry.tools))
end
