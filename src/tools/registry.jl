"""
Tool registry and registration utilities.
"""

"""Initialize and register all tools."""
function initialize_tools!()
    # Register symbolic tools
    register_symbolic_tools!()

    # Register numerical tools
    register_numerical_tools!()

    # Register tensor tools
    register_tensor_tools!()

    # Register coordinate tools
    register_coordinate_tools!()

    # Register propulsion tools
    register_propulsion_tools!()

    # Register matrix tools
    register_matrix_tools!()

    # Register physics tools
    register_physics_tools!()

    # Register verification tools
    register_verification_tools!()
end

"""Get the number of registered tools."""
function tool_count()::Int
    length(list_tools(TOOL_REGISTRY))
end

"""Get tools by runtime category."""
function get_fast_tools()::Vector{ToolDefinition}
    filter(t -> t.typical_runtime in (INSTANT, FAST), collect(values(TOOL_REGISTRY.tools)))
end

"""Get tools that can fail."""
function get_fallible_tools()::Vector{ToolDefinition}
    filter(t -> t.can_fail, collect(values(TOOL_REGISTRY.tools)))
end

"""Print tool registry summary."""
function print_registry_summary()
    println("Tool Registry Summary")
    println("=" ^ 40)
    println("Total tools: $(tool_count())")
    println()

    for domain in instances(ToolDomain)
        tools = get_tools_by_domain(TOOL_REGISTRY, domain)
        if !isempty(tools)
            println("$domain: $(length(tools)) tools")
            for tool in tools
                runtime = tool.typical_runtime
                fallible = tool.can_fail ? " (can fail)" : ""
                println("  - $(tool.name) [$runtime]$fallible")
            end
            println()
        end
    end
end

# Auto-initialize tools when module loads
function __init__()
    initialize_tools!()
end
