"""
Tool execution and result handling.
"""

# Global tool registry
const TOOL_REGISTRY = ToolRegistry()

"""
    select_tools_for_goal(goal::Goal, ctx::AgentContext) -> Vector{ToolDefinition}

Select appropriate tools for executing a goal.
"""
function select_tools_for_goal(goal::Goal, ctx::AgentContext)::Vector{ToolDefinition}
    desc_lower = lowercase(goal.description)
    tools = ToolDefinition[]

    # Match based on goal description keywords
    if occursin("ephemeris", desc_lower) || occursin("planetary", desc_lower)
        tool = get_tool(TOOL_REGISTRY, :get_ephemeris)
        tool !== nothing && push!(tools, tool)

    elseif occursin("transfer", desc_lower) || occursin("hohmann", desc_lower)
        tool = get_tool(TOOL_REGISTRY, :hohmann_transfer)
        tool !== nothing && push!(tools, tool)

    elseif occursin("delta-v", desc_lower) || occursin("delta v", desc_lower)
        tool = get_tool(TOOL_REGISTRY, :delta_v_budget)
        tool !== nothing && push!(tools, tool)

    elseif occursin("eigenvalue", desc_lower)
        tool = get_tool(TOOL_REGISTRY, :eigenvalues)
        tool !== nothing && push!(tools, tool)

    elseif occursin("jacobian", desc_lower)
        tool = get_tool(TOOL_REGISTRY, :jacobian)
        tool !== nothing && push!(tools, tool)

    elseif occursin("derivative", desc_lower) || occursin("differentiate", desc_lower)
        tool = get_tool(TOOL_REGISTRY, :differentiate)
        tool !== nothing && push!(tools, tool)

    elseif occursin("integral", desc_lower) || occursin("integrate", desc_lower)
        tool = get_tool(TOOL_REGISTRY, :integrate)
        tool !== nothing && push!(tools, tool)

    elseif occursin("simplify", desc_lower)
        tool = get_tool(TOOL_REGISTRY, :simplify)
        tool !== nothing && push!(tools, tool)

    elseif occursin("solve", desc_lower)
        if occursin("ode", desc_lower) || occursin("differential", desc_lower)
            tool = get_tool(TOOL_REGISTRY, :solve_ode)
        else
            tool = get_tool(TOOL_REGISTRY, :solve_equation)
        end
        tool !== nothing && push!(tools, tool)

    elseif occursin("verify", desc_lower) || occursin("check", desc_lower)
        if occursin("unit", desc_lower)
            tool = get_tool(TOOL_REGISTRY, :check_units)
        elseif occursin("conservation", desc_lower)
            tool = get_tool(TOOL_REGISTRY, :check_conservation)
        else
            tool = get_tool(TOOL_REGISTRY, :numerical_verify)
        end
        tool !== nothing && push!(tools, tool)
    end

    # If no specific tool found, return empty (will use fallback)
    return tools
end

"""
    execute_with_tool(tool::ToolDefinition, goal::Goal, ctx::AgentContext) -> Any

Execute a goal using a specific tool.
"""
function execute_with_tool(tool::ToolDefinition, goal::Goal, ctx::AgentContext)
    start_time = time_ns()

    # Prepare inputs from context
    inputs = prepare_inputs(tool, goal, ctx)

    # Check preconditions
    for precond in tool.preconditions
        if !precond(inputs)
            throw(ArgumentError("Precondition not satisfied for tool $(tool.name)"))
        end
    end

    # Execute the tool
    result = tool.implementation(inputs)

    # Check postconditions
    for postcond in tool.postconditions
        if !postcond(result, inputs)
            @warn "Postcondition not satisfied for tool $(tool.name)"
        end
    end

    elapsed_ms = Int((time_ns() - start_time) ÷ 1_000_000)

    # Record invocation
    invocation = ToolInvocation(tool.name, inputs, result, elapsed_ms, true)
    record_invocation!(ctx, invocation)

    return result
end

"""Prepare inputs for a tool based on goal and context."""
function prepare_inputs(tool::ToolDefinition, goal::Goal, ctx::AgentContext)::Dict{Symbol, Any}
    inputs = Dict{Symbol, Any}()

    # Get from memory if available
    for param in tool.parameters
        if has_memory(ctx.memory, param.name)
            inputs[param.name] = recall(ctx.memory, param.name)
        elseif !param.required && param.default !== nothing
            inputs[param.name] = param.default
        end
    end

    # Add goal-specific inputs
    inputs[:goal_description] = goal.description

    return inputs
end

"""
    invoke_tool(name::Symbol, ctx::AgentContext; kwargs...) -> Any

Invoke a tool by name with keyword arguments.
"""
function invoke_tool(name::Symbol, ctx::AgentContext; kwargs...)
    tool = get_tool(TOOL_REGISTRY, name)

    if tool === nothing
        error("Unknown tool: $name")
    end

    start_time = time_ns()

    inputs = Dict{Symbol, Any}(kwargs)

    # Check preconditions
    for precond in tool.preconditions
        if !precond(inputs)
            invocation = ToolInvocation(name, inputs, "Precondition failed")
            record_invocation!(ctx, invocation)
            error("Precondition not satisfied for tool $name")
        end
    end

    # Execute
    try
        result = tool.implementation(inputs)

        elapsed_ms = Int((time_ns() - start_time) ÷ 1_000_000)
        invocation = ToolInvocation(name, inputs, result, elapsed_ms, true)
        record_invocation!(ctx, invocation)

        return result

    catch e
        elapsed_ms = Int((time_ns() - start_time) ÷ 1_000_000)
        invocation = ToolInvocation(name, inputs, string(e))
        record_invocation!(ctx, invocation)
        rethrow()
    end
end

"""
    register_tool!(tool::ToolDefinition)

Register a tool in the global registry.
"""
function register_tool!(tool::ToolDefinition)
    register!(TOOL_REGISTRY, tool)
end

"""
    list_available_tools() -> Vector{Symbol}

List all registered tools.
"""
function list_available_tools()::Vector{Symbol}
    list_tools(TOOL_REGISTRY)
end

"""
    get_tools_for_domain(domain::ToolDomain) -> Vector{ToolDefinition}

Get all tools in a specific domain.
"""
function get_tools_for_domain(domain::ToolDomain)::Vector{ToolDefinition}
    get_tools_by_domain(TOOL_REGISTRY, domain)
end
