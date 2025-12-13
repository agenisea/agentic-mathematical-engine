"""
Optimization strategy for finding optimal parameters.
"""

"""
Strategy for optimization problems.
"""
struct OptimizationStrategy <: Strategy end

function applicable(::OptimizationStrategy, intent::Intent)::Bool
    intent.type == OPTIMIZATION
end

function confidence(::OptimizationStrategy, intent::Intent)::Float64
    0.8
end

function execute(::OptimizationStrategy, intent::Intent, ctx::AgentContext)
    reasoning = String[]

    push!(reasoning, "Setting up optimization problem")

    query_lower = lowercase(intent.description)

    # Identify optimization type
    if occursin("trajectory", query_lower) || occursin("delta-v", query_lower) || occursin("fuel", query_lower)
        return optimize_trajectory(intent, ctx, reasoning)
    elseif occursin("staging", query_lower) || occursin("rocket", query_lower)
        return optimize_staging(intent, ctx, reasoning)
    elseif occursin("launch", query_lower) && occursin("window", query_lower)
        return optimize_launch_window(intent, ctx, reasoning)
    else
        return general_optimization(intent, ctx, reasoning)
    end
end

function optimize_trajectory(intent::Intent, ctx::AgentContext, reasoning::Vector{String})
    push!(reasoning, "Trajectory optimization")

    # Get departure and arrival bodies
    bodies = get(intent.entities, :bodies, [:earth, :mars])
    departure = length(bodies) >= 1 ? bodies[1] : :earth
    arrival = length(bodies) >= 2 ? bodies[2] : :mars

    push!(reasoning, "Optimizing trajectory: $departure → $arrival")

    # Baseline: Hohmann transfer
    dep_data = get_body(departure)
    arr_data = get_body(arrival)

    if dep_data === nothing || arr_data === nothing
        return StrategyResult(false, nothing, Dict(), false, 0.0,
            vcat(reasoning, ["Body data not found"]))
    end

    r1 = dep_data.semi_major_axis
    r2 = arr_data.semi_major_axis
    mu = Constants.mu_sun

    # Compute Hohmann as baseline
    hohmann = invoke_tool(:hohmann_transfer, ctx, r1=r1, r2=r2, mu=mu)

    push!(reasoning, "Hohmann transfer Δv: $(hohmann.delta_v_total)")

    # For optimization, consider different transfer times
    push!(reasoning, "Exploring transfer time vs Δv trade-off...")

    # Bi-elliptic could be better for large r2/r1 ratios
    ratio = ustrip(r2) / ustrip(r1)
    push!(reasoning, "Orbit ratio r₂/r₁ = $(round(ratio, digits=2))")

    if ratio > 11.94
        push!(reasoning, "Ratio > 11.94: Bi-elliptic MAY be more efficient")
        push!(reasoning, "Computing bi-elliptic option...")

        # Bi-elliptic with intermediate radius at infinity gives minimum Δv
        # But practically, we use finite intermediate radius

        # For demonstration, use intermediate at 2*r2
        r_intermediate = 2 * ustrip(u"m", r2)

        # First burn: r1 to r_intermediate
        a1 = (ustrip(u"m", r1) + r_intermediate) / 2
        v1_circ = sqrt(ustrip(u"m^3/s^2", mu) / ustrip(u"m", r1))
        v1_transfer = sqrt(ustrip(u"m^3/s^2", mu) * (2/ustrip(u"m", r1) - 1/a1))
        dv1 = abs(v1_transfer - v1_circ)

        # Second burn at r_intermediate
        a2 = (r_intermediate + ustrip(u"m", r2)) / 2
        v_int_1 = sqrt(ustrip(u"m^3/s^2", mu) * (2/r_intermediate - 1/a1))
        v_int_2 = sqrt(ustrip(u"m^3/s^2", mu) * (2/r_intermediate - 1/a2))
        dv2 = abs(v_int_2 - v_int_1)

        # Third burn at r2
        v2_transfer = sqrt(ustrip(u"m^3/s^2", mu) * (2/ustrip(u"m", r2) - 1/a2))
        v2_circ = sqrt(ustrip(u"m^3/s^2", mu) / ustrip(u"m", r2))
        dv3 = abs(v2_circ - v2_transfer)

        dv_bielliptic = dv1 + dv2 + dv3

        push!(reasoning, "Bi-elliptic Δv: $(round(dv_bielliptic, digits=1)) m/s")
        push!(reasoning, "Hohmann Δv: $(round(ustrip(u"m/s", hohmann.delta_v_total), digits=1)) m/s")

        better = dv_bielliptic < ustrip(u"m/s", hohmann.delta_v_total) ? "Bi-elliptic" : "Hohmann"
        push!(reasoning, "Optimal: $better transfer")
    else
        push!(reasoning, "Ratio < 11.94: Hohmann is optimal for minimum Δv")
    end

    result = (
        optimal_transfer = ratio > 11.94 ? :bi_elliptic_possible : :hohmann,
        hohmann_delta_v = hohmann.delta_v_total,
        hohmann_time = hohmann.transfer_time,
        orbit_ratio = ratio
    )

    return StrategyResult(
        true,
        result,
        Dict(:hohmann => hohmann),
        true,
        0.9,
        reasoning
    )
end

function optimize_staging(intent::Intent, ctx::AgentContext, reasoning::Vector{String})
    push!(reasoning, "Rocket staging optimization")

    # Extract requirements
    delta_v = get(intent.constraints, :delta_v, 10000u"m/s")
    payload = get(intent.constraints, :payload, 1000u"kg")
    num_stages = get(intent.constraints, :stages, 2)

    push!(reasoning, "Requirements:")
    push!(reasoning, "  Total Δv: $delta_v")
    push!(reasoning, "  Payload: $payload")
    push!(reasoning, "  Stages: $num_stages")

    # Assume typical Isp and structural ratios
    isp = 350u"s"  # Typical kerolox
    epsilon = 0.1  # Structural mass fraction

    isps = fill(isp, num_stages)
    epsilons = fill(epsilon, num_stages)

    push!(reasoning, "Assumptions:")
    push!(reasoning, "  Isp per stage: $isp")
    push!(reasoning, "  Structural fraction: $epsilon")

    result = invoke_tool(:staging_optimization, ctx,
        total_delta_v = delta_v,
        num_stages = num_stages,
        stage_isps = isps,
        structural_ratios = epsilons,
        payload_mass = payload
    )

    push!(reasoning, "Optimal staging computed")
    push!(reasoning, "Total initial mass: $(result.total_mass)")
    push!(reasoning, "Payload ratio: $(round(result.payload_ratio * 100, digits=2))%")

    return StrategyResult(
        true,
        result,
        Dict(),
        true,
        0.85,
        reasoning
    )
end

function optimize_launch_window(intent::Intent, ctx::AgentContext, reasoning::Vector{String})
    push!(reasoning, "Launch window optimization")

    # Get target body
    bodies = get(intent.entities, :bodies, [:mars])
    target = first(bodies)

    push!(reasoning, "Finding optimal launch windows to $target")

    # Synodic period calculation
    if target == :mars
        T_earth = 365.25  # days
        T_mars = 686.98  # days
        T_synodic = 1 / (1/T_earth - 1/T_mars)
        push!(reasoning, "Earth-Mars synodic period: $(round(T_synodic, digits=1)) days")
        push!(reasoning, "Launch windows occur approximately every $(round(T_synodic/365.25, digits=1)) years")
    end

    # For full optimization, would scan through launch dates
    push!(reasoning, "Full porkchop plot analysis would scan:")
    push!(reasoning, "  - Launch dates over synodic period")
    push!(reasoning, "  - Time of flight variations")
    push!(reasoning, "  - C3 (departure energy) contours")

    result = (
        target = target,
        synodic_period_days = T_synodic,
        note = "Full porkchop plot analysis recommended for mission planning"
    )

    return StrategyResult(
        true,
        result,
        Dict(),
        true,
        0.7,
        reasoning
    )
end

function general_optimization(intent::Intent, ctx::AgentContext, reasoning::Vector{String})
    push!(reasoning, "General optimization problem")
    push!(reasoning, "Please specify:")
    push!(reasoning, "  - Objective function to minimize/maximize")
    push!(reasoning, "  - Design variables")
    push!(reasoning, "  - Constraints (if any)")
    push!(reasoning, "")
    push!(reasoning, "Available optimization types:")
    push!(reasoning, "  - Trajectory optimization")
    push!(reasoning, "  - Rocket staging optimization")
    push!(reasoning, "  - Launch window optimization")
    push!(reasoning, "  - General nonlinear optimization")

    result = (
        status = :awaiting_specification,
        required = ["objective", "variables", "constraints"]
    )

    return StrategyResult(
        true,
        result,
        Dict(),
        true,
        0.5,
        reasoning
    )
end
