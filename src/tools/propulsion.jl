"""
Propulsion and mission design tools.
"""

using Unitful
using LinearAlgebra

"""Register all propulsion tools."""
function register_propulsion_tools!()
    # Rocket equation tool
    register_tool!(ToolDefinition(
        :rocket_equation,
        "Apply Tsiolkovsky rocket equation",
        PROPULSION,
        [
            ParameterDef(:delta_v, Any, false, "Required delta-v"),
            ParameterDef(:mass_ratio, Float64, false, "Mass ratio (m0/mf)"),
            ParameterDef(:isp, Any, true, "Specific impulse"),
        ],
        ReturnDef(Any, "Delta-v or mass ratio"),
        Function[],
        Function[],
        INSTANT,
        false,
        false,
        rocket_equation_impl
    ))

    # Hohmann transfer tool
    register_tool!(ToolDefinition(
        :hohmann_transfer,
        "Compute Hohmann transfer orbit parameters",
        PROPULSION,
        [
            ParameterDef(:r1, Any, true, "Initial orbit radius"),
            ParameterDef(:r2, Any, true, "Final orbit radius"),
            ParameterDef(:mu, Any, true, "Gravitational parameter"),
        ],
        ReturnDef(Any, "Delta-v's and transfer time"),
        Function[],
        Function[],
        INSTANT,
        false,
        true,
        hohmann_impl
    ))

    # Lambert problem tool
    register_tool!(ToolDefinition(
        :lambert_problem,
        "Solve Lambert's problem for orbit transfer",
        PROPULSION,
        [
            ParameterDef(:r1, Vector, true, "Initial position"),
            ParameterDef(:r2, Vector, true, "Final position"),
            ParameterDef(:tof, Any, true, "Time of flight"),
            ParameterDef(:mu, Any, true, "Gravitational parameter"),
            ParameterDef(:prograde, Bool, false, "Prograde transfer", Function[], true),
        ],
        ReturnDef(Any, "Initial and final velocities"),
        Function[],
        Function[],
        FAST,
        true,
        true,
        lambert_impl
    ))

    # Gravity assist tool
    register_tool!(ToolDefinition(
        :gravity_assist,
        "Compute gravity assist flyby",
        PROPULSION,
        [
            ParameterDef(:v_infinity_in, Vector, true, "Incoming hyperbolic velocity"),
            ParameterDef(:body, Symbol, true, "Flyby body"),
            ParameterDef(:periapsis, Any, true, "Periapsis altitude"),
        ],
        ReturnDef(Any, "Outgoing velocity and turn angle"),
        Function[],
        Function[],
        FAST,
        true,
        true,
        gravity_assist_impl
    ))

    # Delta-v budget tool
    register_tool!(ToolDefinition(
        :delta_v_budget,
        "Compute complete mission delta-v budget",
        PROPULSION,
        [
            ParameterDef(:maneuvers, Vector, true, "List of maneuver delta-v's"),
            ParameterDef(:margin_percent, Float64, false, "Margin to add", Function[], 10.0),
        ],
        ReturnDef(Any, "Itemized budget with totals"),
        Function[],
        Function[],
        INSTANT,
        false,
        true,
        delta_v_budget_impl
    ))

    # Staging optimization tool
    register_tool!(ToolDefinition(
        :staging_optimization,
        "Optimize rocket staging for given delta-v",
        PROPULSION,
        [
            ParameterDef(:total_delta_v, Any, true, "Total delta-v requirement"),
            ParameterDef(:num_stages, Int, true, "Number of stages"),
            ParameterDef(:stage_isps, Vector, true, "Isp per stage"),
            ParameterDef(:structural_ratios, Vector, true, "Structural mass fractions"),
            ParameterDef(:payload_mass, Any, true, "Final payload mass"),
        ],
        ReturnDef(Any, "Optimal mass distribution"),
        Function[],
        Function[],
        FAST,
        true,
        true,
        staging_impl
    ))

    # Orbital velocity tool
    register_tool!(ToolDefinition(
        :orbital_velocity,
        "Compute circular orbital velocity at given altitude",
        PROPULSION,
        [
            ParameterDef(:altitude, Any, false, "Altitude above surface"),
            ParameterDef(:radius, Any, false, "Orbital radius from center"),
            ParameterDef(:body, Symbol, false, "Central body (default: Earth)", Function[], :Earth),
            ParameterDef(:goal_description, String, false, "Description of the computation"),
        ],
        ReturnDef(Any, "Orbital velocity and period"),
        Function[],
        Function[],
        INSTANT,
        false,
        true,
        orbital_velocity_impl
    ))
end

# Standard gravity for Isp conversion
const g0 = 9.80665  # m/s²

# Implementation functions

function rocket_equation_impl(inputs::Dict{Symbol, Any})
    isp = inputs[:isp]
    isp_s = ustrip(u"s", isp)
    ve = isp_s * g0  # Exhaust velocity in m/s

    if haskey(inputs, :delta_v) && inputs[:delta_v] !== nothing
        # Solve for mass ratio
        dv = ustrip(u"m/s", inputs[:delta_v])
        mass_ratio = exp(dv / ve)
        return (
            mass_ratio = mass_ratio,
            delta_v = inputs[:delta_v],
            isp = isp,
            exhaust_velocity = ve * 1u"m/s"
        )
    elseif haskey(inputs, :mass_ratio) && inputs[:mass_ratio] !== nothing
        # Solve for delta-v
        mr = inputs[:mass_ratio]
        dv = ve * log(mr)
        return (
            delta_v = dv * 1u"m/s",
            mass_ratio = mr,
            isp = isp,
            exhaust_velocity = ve * 1u"m/s"
        )
    else
        error("Must provide either delta_v or mass_ratio")
    end
end

function hohmann_impl(inputs::Dict{Symbol, Any})
    r1 = ustrip(u"m", inputs[:r1])
    r2 = ustrip(u"m", inputs[:r2])
    mu = ustrip(u"m^3/s^2", inputs[:mu])

    # Vis-viva equation: v = sqrt(mu * (2/r - 1/a))

    # Initial circular velocity
    v1_circ = sqrt(mu / r1)

    # Final circular velocity
    v2_circ = sqrt(mu / r2)

    # Transfer orbit semi-major axis
    a_transfer = (r1 + r2) / 2

    # Velocity at periapsis of transfer orbit
    v1_transfer = sqrt(mu * (2/r1 - 1/a_transfer))

    # Velocity at apoapsis of transfer orbit
    v2_transfer = sqrt(mu * (2/r2 - 1/a_transfer))

    # Delta-v's
    dv1 = abs(v1_transfer - v1_circ)
    dv2 = abs(v2_circ - v2_transfer)
    dv_total = dv1 + dv2

    # Transfer time (half orbital period)
    T_transfer = π * sqrt(a_transfer^3 / mu)

    return (
        delta_v_departure = dv1 * 1u"m/s",
        delta_v_arrival = dv2 * 1u"m/s",
        delta_v_total = dv_total * 1u"m/s",
        transfer_time = T_transfer * 1u"s",
        transfer_orbit_sma = a_transfer * 1u"m"
    )
end

function lambert_impl(inputs::Dict{Symbol, Any})
    r1 = ustrip.(u"m", inputs[:r1])
    r2 = ustrip.(u"m", inputs[:r2])
    tof = ustrip(u"s", inputs[:tof])
    mu = ustrip(u"m^3/s^2", inputs[:mu])
    prograde = get(inputs, :prograde, true)

    # Magnitudes
    r1_mag = norm(r1)
    r2_mag = norm(r2)

    # Geometry
    cos_dnu = dot(r1, r2) / (r1_mag * r2_mag)
    sin_dnu = norm(cross(r1, r2)) / (r1_mag * r2_mag)
    if !prograde
        sin_dnu = -sin_dnu
    end
    dnu = atan(sin_dnu, cos_dnu)

    # Chord
    c = sqrt(r1_mag^2 + r2_mag^2 - 2*r1_mag*r2_mag*cos_dnu)

    # Semi-perimeter
    s = (r1_mag + r2_mag + c) / 2

    # Minimum energy semi-major axis
    a_min = s / 2

    # This is a simplified Lambert solver - full implementation would use
    # universal variable formulation or iterative methods

    # For now, estimate using parabolic transfer time
    a = a_min * 1.1  # Slightly larger than minimum

    # Compute velocities using vis-viva and angular momentum
    p = a * (1 - ((r1_mag + r2_mag - c)/(4*a))^2)

    f = 1 - r2_mag/p * (1 - cos_dnu)
    g = r1_mag * r2_mag * sin_dnu / sqrt(mu * p)
    g_dot = 1 - r1_mag/p * (1 - cos_dnu)

    v1 = (r2 - f * r1) / g
    v2 = (g_dot * r2 - r1) / g

    return (
        v1 = v1 * 1u"m/s",
        v2 = v2 * 1u"m/s",
        delta_v_departure = norm(v1) * 1u"m/s",
        delta_v_arrival = norm(v2) * 1u"m/s"
    )
end

function gravity_assist_impl(inputs::Dict{Symbol, Any})
    v_inf_in = ustrip.(u"m/s", inputs[:v_infinity_in])
    body = inputs[:body]
    rp = ustrip(u"m", inputs[:periapsis])

    # Get body data
    body_data = get_body(body)
    if body_data === nothing
        error("Unknown body: $body")
    end

    mu = ustrip(u"m^3/s^2", body_data.mu)
    R = ustrip(u"m", body_data.radius)

    # Periapsis radius (altitude + body radius)
    rp_total = rp + R

    # Hyperbolic excess velocity magnitude
    v_inf = norm(v_inf_in)

    # Turn angle
    delta = 2 * asin(1 / (1 + rp_total * v_inf^2 / mu))

    # Rotate v_infinity by turn angle (simplified: in orbital plane)
    # Full implementation would consider B-plane geometry

    v_inf_out_mag = v_inf  # Energy conserved

    # Simple rotation (around z-axis)
    cos_d = cos(delta)
    sin_d = sin(delta)
    v_inf_out = [
        v_inf_in[1] * cos_d - v_inf_in[2] * sin_d,
        v_inf_in[1] * sin_d + v_inf_in[2] * cos_d,
        v_inf_in[3]
    ]

    return (
        v_infinity_out = v_inf_out * 1u"m/s",
        turn_angle = delta,
        turn_angle_deg = rad2deg(delta),
        delta_v_gained = norm(v_inf_out - v_inf_in) * 1u"m/s",
        periapsis_velocity = sqrt(v_inf^2 + 2*mu/rp_total) * 1u"m/s"
    )
end

function delta_v_budget_impl(inputs::Dict{Symbol, Any})
    maneuvers = inputs[:maneuvers]
    margin_pct = get(inputs, :margin_percent, 10.0)

    # Sum maneuvers
    total = sum(ustrip.(u"m/s", maneuvers))

    # Add margin
    margin = total * margin_pct / 100
    total_with_margin = total + margin

    return (
        maneuvers = maneuvers,
        subtotal = total * 1u"m/s",
        margin_percent = margin_pct,
        margin = margin * 1u"m/s",
        total = total_with_margin * 1u"m/s"
    )
end

function staging_impl(inputs::Dict{Symbol, Any})
    dv_total = ustrip(u"m/s", inputs[:total_delta_v])
    n = inputs[:num_stages]
    isps = ustrip.(u"s", inputs[:stage_isps])
    epsilons = inputs[:structural_ratios]
    m_payload = ustrip(u"kg", inputs[:payload_mass])

    # For optimal staging with different Isp and structural ratios,
    # use Lagrange multipliers or numerical optimization

    # Simplified: equal delta-v per stage
    dv_per_stage = dv_total / n

    masses = Float64[]
    m_final = m_payload

    for i in n:-1:1
        ve = isps[i] * g0
        eps = epsilons[i]

        # Mass ratio for this stage
        mr = exp(dv_per_stage / ve)

        # Propellant mass fraction
        # m_prop = m0 - m_struct - m_payload_above
        # m_struct = eps * (m_prop + m_struct) = eps * (m0 - m_payload_above)

        # m0 / m_final = mr
        m0 = m_final * mr
        m_struct = eps * (m0 - m_final)
        m_prop = m0 - m_struct - m_final

        pushfirst!(masses, (
            stage = i,
            total_mass = m0,
            propellant_mass = m_prop,
            structural_mass = m_struct,
            delta_v = dv_per_stage
        ))

        m_final = m0
    end

    return (
        stages = masses,
        total_mass = masses[1].total_mass * 1u"kg",
        payload_mass = m_payload * 1u"kg",
        payload_ratio = m_payload / masses[1].total_mass,
        total_delta_v = dv_total * 1u"m/s"
    )
end

# Body constants for orbital calculations
const BODY_DATA = Dict{Symbol, NamedTuple{(:radius_km, :mu_km3s2), Tuple{Float64, Float64}}}(
    :Earth => (radius_km = 6371.0, mu_km3s2 = 398600.4418),
    :Moon => (radius_km = 1737.4, mu_km3s2 = 4902.8),
    :Mars => (radius_km = 3389.5, mu_km3s2 = 42828.37),
    :Venus => (radius_km = 6051.8, mu_km3s2 = 324859.0),
    :Jupiter => (radius_km = 69911.0, mu_km3s2 = 126686534.0),
    :Saturn => (radius_km = 58232.0, mu_km3s2 = 37931187.0),
    :Sun => (radius_km = 695700.0, mu_km3s2 = 132712440018.0),
)

"""
Compute circular orbital velocity at a given altitude or radius.
v = sqrt(μ/r) for circular orbit
"""
function orbital_velocity_impl(inputs::Dict{Symbol, Any})
    body_sym = get(inputs, :body, :Earth)
    desc = get(inputs, :goal_description, "")

    # Get body data
    body_data = get(BODY_DATA, body_sym, BODY_DATA[:Earth])
    R = body_data.radius_km  # km
    mu = body_data.mu_km3s2  # km³/s²

    # Determine orbital radius
    r = nothing

    # Check if radius provided directly
    if haskey(inputs, :radius) && inputs[:radius] !== nothing
        r = try
            ustrip(u"km", inputs[:radius])
        catch
            Float64(inputs[:radius])
        end
    # Check if altitude provided
    elseif haskey(inputs, :altitude) && inputs[:altitude] !== nothing
        alt = try
            ustrip(u"km", inputs[:altitude])
        catch
            Float64(inputs[:altitude])
        end
        r = R + alt
    # Try to extract from description
    elseif !isempty(desc)
        alt = extract_altitude_from_description(desc)
        if alt !== nothing
            r = R + alt
        end
    end

    # Default to LEO altitude if nothing found
    if r === nothing
        r = R + 400.0  # Default 400 km LEO
    end

    # Compute circular orbital velocity: v = sqrt(μ/r)
    v = sqrt(mu / r)  # km/s

    # Orbital period: T = 2π * sqrt(r³/μ)
    T = 2 * π * sqrt(r^3 / mu)  # seconds

    return Dict{Symbol, Any}(
        :velocity_km_s => v,
        :velocity_m_s => v * 1000,
        :orbital_radius_km => r,
        :altitude_km => r - R,
        :period_seconds => T,
        :period_minutes => T / 60,
        :body => body_sym,
        :gravitational_parameter => mu,
        :body_radius_km => R,
        :formula => "v = √(μ/r) = √($(round(mu, digits=2))/$(round(r, digits=2))) = $(round(v, digits=4)) km/s"
    )
end

"""Extract altitude value from goal description."""
function extract_altitude_from_description(desc::String)
    # Look for patterns like "400km", "400 km", "400km altitude"
    patterns = [
        r"(\d+(?:\.\d+)?)\s*km",
        r"altitude.*?(\d+(?:\.\d+)?)",
        r"(\d+(?:\.\d+)?)\s*kilometers",
    ]

    for pattern in patterns
        m = match(pattern, lowercase(desc))
        if m !== nothing
            return parse(Float64, m.captures[1])
        end
    end

    return nothing
end
