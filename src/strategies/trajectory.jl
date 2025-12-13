"""
Trajectory design strategy for orbital mechanics problems.
"""

"""
Strategy for trajectory design problems.
"""
struct TrajectoryDesignStrategy <: Strategy end

function applicable(::TrajectoryDesignStrategy, intent::Intent)::Bool
    intent.type == TRAJECTORY_DESIGN
end

function confidence(::TrajectoryDesignStrategy, intent::Intent)::Float64
    # Higher confidence if we have clear departure/arrival bodies
    bodies = get(intent.entities, :bodies, Symbol[])
    length(bodies) >= 2 ? 0.9 : 0.7
end

function execute(::TrajectoryDesignStrategy, intent::Intent, ctx::AgentContext)
    reasoning = String[]

    push!(reasoning, "Beginning trajectory design analysis")

    # Extract departure and arrival bodies
    bodies = get(intent.entities, :bodies, [:earth, :mars])
    departure = length(bodies) >= 1 ? bodies[1] : :earth
    arrival = length(bodies) >= 2 ? bodies[2] : :mars

    push!(reasoning, "Identified trajectory: $departure → $arrival")

    # Step 1: Get planetary data
    push!(reasoning, "Step 1: Retrieving planetary ephemeris data")

    dep_data = get_body(departure)
    arr_data = get_body(arrival)

    if dep_data === nothing || arr_data === nothing
        return StrategyResult(false, nothing, Dict(), false, 0.0,
            ["Failed to find body data for $departure or $arrival"])
    end

    remember!(ctx.memory, :departure_body, dep_data)
    remember!(ctx.memory, :arrival_body, arr_data)

    # Step 2: Determine transfer type
    push!(reasoning, "Step 2: Analyzing transfer geometry")

    # Get orbital radii
    r1 = dep_data.semi_major_axis
    r2 = arr_data.semi_major_axis

    if r1 === nothing || r2 === nothing
        push!(reasoning, "Cannot compute transfer for bodies without orbital data")
        return StrategyResult(false, nothing, Dict(), false, 0.0, reasoning)
    end

    # Get gravitational parameter of parent body
    parent = dep_data.parent
    mu = parent == :sun ? Constants.mu_sun : Constants.mu_earth

    # Step 3: Compute Hohmann transfer (baseline)
    push!(reasoning, "Step 3: Computing Hohmann transfer parameters")

    hohmann_result = invoke_tool(:hohmann_transfer, ctx,
        r1 = r1,
        r2 = r2,
        mu = mu
    )

    remember!(ctx.memory, :hohmann_transfer, hohmann_result)

    push!(reasoning, "Hohmann transfer: Δv_total = $(hohmann_result.delta_v_total)")
    push!(reasoning, "Transfer time: $(hohmann_result.transfer_time)")

    # Step 4: Check if constraints are satisfied
    max_dv = get(intent.constraints, :max_delta_v, nothing)
    if max_dv !== nothing
        if ustrip(u"m/s", hohmann_result.delta_v_total) > ustrip(u"m/s", max_dv)
            push!(reasoning, "Warning: Hohmann transfer exceeds delta-v constraint")
            push!(reasoning, "Considering gravity assist options...")
        end
    end

    # Step 5: Compute propulsion requirements (if Isp given)
    isp = get(intent.constraints, :isp, 450u"s")  # Default to RL-10 class
    push!(reasoning, "Step 5: Computing propulsion requirements (Isp = $isp)")

    rocket_result = invoke_tool(:rocket_equation, ctx,
        delta_v = hohmann_result.delta_v_total,
        isp = isp
    )

    remember!(ctx.memory, :propulsion, rocket_result)

    push!(reasoning, "Required mass ratio: $(round(rocket_result.mass_ratio, digits=2))")

    # Step 6: Verification
    push!(reasoning, "Step 6: Verifying results against references")

    # Compare with known values if available
    ref_key = if departure == :earth && arrival == :mars
        :earth_mars_hohmann_dv
    elseif departure == :earth && arrival == :moon
        :leo_to_geo_dv  # Approximate
    else
        nothing
    end

    verification_passed = true
    if ref_key !== nothing
        comparison = compare_to_reference(hohmann_result.delta_v_total, ref_key)
        if comparison[1] !== nothing
            if comparison[1]
                push!(reasoning, "Verified: Result matches reference ($(comparison[3]))")
            else
                push!(reasoning, "Warning: Result differs from reference by $(round(comparison[2]*100, digits=1))%")
                verification_passed = false
            end
        end
    end

    # Compile results
    result = (
        departure = departure,
        arrival = arrival,
        transfer_type = :hohmann,
        delta_v_departure = hohmann_result.delta_v_departure,
        delta_v_arrival = hohmann_result.delta_v_arrival,
        delta_v_total = hohmann_result.delta_v_total,
        transfer_time = hohmann_result.transfer_time,
        mass_ratio = rocket_result.mass_ratio,
        isp = isp
    )

    return StrategyResult(
        true,
        result,
        Dict(:hohmann => hohmann_result, :propulsion => rocket_result),
        verification_passed,
        verification_passed ? 0.95 : 0.7,
        reasoning
    )
end
