"""
Coordinate system and orbital mechanics tools.
"""

using LinearAlgebra
using Unitful
using UnitfulAstro

"""Register all coordinate tools."""
function register_coordinate_tools!()
    # Transform coordinates tool
    register_tool!(ToolDefinition(
        :transform_coordinates,
        "Transform between coordinate systems",
        COORDINATE,
        [
            ParameterDef(:position, Vector, true, "Position vector"),
            ParameterDef(:source_frame, Symbol, true, "Source coordinate system"),
            ParameterDef(:target_frame, Symbol, true, "Target coordinate system"),
            ParameterDef(:velocity, Vector, false, "Velocity vector"),
        ],
        ReturnDef(Any, "Transformed coordinates"),
        Function[],
        Function[],
        FAST,
        false,
        true,
        transform_coordinates_impl
    ))

    # Solve Kepler tool
    register_tool!(ToolDefinition(
        :solve_kepler,
        "Solve Kepler's equation for eccentric/true anomaly",
        COORDINATE,
        [
            ParameterDef(:mean_anomaly, Float64, true, "Mean anomaly M (radians)"),
            ParameterDef(:eccentricity, Float64, true, "Orbital eccentricity e"),
        ],
        ReturnDef(Tuple, "(eccentric_anomaly, true_anomaly)"),
        [inputs -> 0 <= inputs[:eccentricity] < 1],
        Function[],
        INSTANT,
        false,
        false,
        solve_kepler_impl
    ))

    # Orbital elements to state tool
    register_tool!(ToolDefinition(
        :orbital_elements_to_state,
        "Convert orbital elements to state vector",
        COORDINATE,
        [
            ParameterDef(:a, Any, true, "Semi-major axis"),
            ParameterDef(:e, Float64, true, "Eccentricity"),
            ParameterDef(:i, Float64, true, "Inclination (radians)"),
            ParameterDef(:Omega, Float64, true, "RAAN (radians)"),
            ParameterDef(:omega, Float64, true, "Argument of periapsis (radians)"),
            ParameterDef(:nu, Float64, true, "True anomaly (radians)"),
            ParameterDef(:mu, Any, true, "Gravitational parameter"),
        ],
        ReturnDef(Any, "State vector (position, velocity)"),
        Function[],
        Function[],
        INSTANT,
        false,
        true,
        elements_to_state_impl
    ))

    # State to orbital elements tool
    register_tool!(ToolDefinition(
        :state_to_orbital_elements,
        "Convert state vector to orbital elements",
        COORDINATE,
        [
            ParameterDef(:position, Vector, true, "Position vector"),
            ParameterDef(:velocity, Vector, true, "Velocity vector"),
            ParameterDef(:mu, Any, true, "Gravitational parameter"),
        ],
        ReturnDef(Any, "Keplerian orbital elements"),
        Function[],
        Function[],
        INSTANT,
        true,  # Can fail for hyperbolic orbits
        true,
        state_to_elements_impl
    ))

    # Get ephemeris tool
    register_tool!(ToolDefinition(
        :get_ephemeris,
        "Get position/velocity of solar system body",
        COORDINATE,
        [
            ParameterDef(:body, Symbol, true, "Body name (e.g., :mars)"),
            ParameterDef(:epoch, Any, false, "Time (defaults to J2000)"),
            ParameterDef(:frame, Symbol, false, "Reference frame", Function[], :ICRF),
        ],
        ReturnDef(Any, "Body state at epoch"),
        Function[],
        Function[],
        FAST,
        false,
        true,
        get_ephemeris_impl
    ))

    # Convert units tool
    register_tool!(ToolDefinition(
        :convert_units,
        "Convert between physical units",
        COORDINATE,
        [
            ParameterDef(:value, Any, true, "Value with units"),
            ParameterDef(:target_units, Any, true, "Target units"),
        ],
        ReturnDef(Any, "Converted value"),
        Function[],
        Function[],
        INSTANT,
        true,  # Can fail for incompatible dimensions
        false,
        convert_units_impl
    ))
end

# Implementation functions

function transform_coordinates_impl(inputs::Dict{Symbol, Any})
    pos = inputs[:position]
    source = inputs[:source_frame]
    target = inputs[:target_frame]
    vel = get(inputs, :velocity, nothing)

    # Cartesian <-> Spherical
    if source == :cartesian && target == :spherical
        x, y, z = pos
        r = sqrt(x^2 + y^2 + z^2)
        theta = acos(z / r)
        phi = atan(y, x)
        return (position = [r, theta, phi], frame = :spherical)

    elseif source == :spherical && target == :cartesian
        r, theta, phi = pos
        x = r * sin(theta) * cos(phi)
        y = r * sin(theta) * sin(phi)
        z = r * cos(theta)
        return (position = [x, y, z], frame = :cartesian)

    # Cartesian <-> Cylindrical
    elseif source == :cartesian && target == :cylindrical
        x, y, z = pos
        rho = sqrt(x^2 + y^2)
        phi = atan(y, x)
        return (position = [rho, phi, z], frame = :cylindrical)

    elseif source == :cylindrical && target == :cartesian
        rho, phi, z = pos
        x = rho * cos(phi)
        y = rho * sin(phi)
        return (position = [x, y, z], frame = :cartesian)

    else
        # Identity transform for same frame
        return (position = pos, frame = target)
    end
end

function solve_kepler_impl(inputs::Dict{Symbol, Any})
    M = inputs[:mean_anomaly]
    e = inputs[:eccentricity]

    # Newton-Raphson iteration for Kepler's equation: E - e*sin(E) = M
    E = M  # Initial guess
    for _ in 1:50
        f = E - e * sin(E) - M
        f_prime = 1 - e * cos(E)
        E_new = E - f / f_prime
        if abs(E_new - E) < 1e-12
            break
        end
        E = E_new
    end

    # True anomaly from eccentric anomaly
    nu = 2 * atan(sqrt((1 + e) / (1 - e)) * tan(E / 2))

    return (eccentric_anomaly = E, true_anomaly = nu)
end

function elements_to_state_impl(inputs::Dict{Symbol, Any})
    a = inputs[:a]
    e = inputs[:e]
    i = inputs[:i]
    Omega = inputs[:Omega]
    omega = inputs[:omega]
    nu = inputs[:nu]
    mu = inputs[:mu]

    # Strip units for calculation
    a_val = ustrip(u"m", a)
    mu_val = ustrip(u"m^3/s^2", mu)

    # Position in orbital plane
    p = a_val * (1 - e^2)  # Semi-latus rectum
    r = p / (1 + e * cos(nu))

    # Position in perifocal frame
    r_pqw = [r * cos(nu), r * sin(nu), 0.0]

    # Velocity in perifocal frame
    v_pqw = sqrt(mu_val / p) * [-sin(nu), e + cos(nu), 0.0]

    # Rotation matrix from perifocal to inertial
    R = perifocal_to_inertial_matrix(Omega, i, omega)

    # Transform to inertial frame
    r_ijk = R * r_pqw
    v_ijk = R * v_pqw

    return (
        position = r_ijk * 1u"m",
        velocity = v_ijk * 1u"m/s",
        frame = :ICRF
    )
end

function perifocal_to_inertial_matrix(Omega, i, omega)
    # Rotation matrix: R = Rz(-Omega) * Rx(-i) * Rz(-omega)
    cO, sO = cos(Omega), sin(Omega)
    ci, si = cos(i), sin(i)
    co, so = cos(omega), sin(omega)

    R = [
        cO*co - sO*ci*so   -cO*so - sO*ci*co   sO*si;
        sO*co + cO*ci*so   -sO*so + cO*ci*co  -cO*si;
        si*so               si*co               ci
    ]

    return R
end

function state_to_elements_impl(inputs::Dict{Symbol, Any})
    r = inputs[:position]
    v = inputs[:velocity]
    mu = inputs[:mu]

    # Strip units
    r_vec = ustrip.(u"m", r)
    v_vec = ustrip.(u"m/s", v)
    mu_val = ustrip(u"m^3/s^2", mu)

    r_mag = norm(r_vec)
    v_mag = norm(v_vec)

    # Specific angular momentum
    h = cross(r_vec, v_vec)
    h_mag = norm(h)

    # Node vector
    n = cross([0, 0, 1], h)
    n_mag = norm(n)

    # Eccentricity vector
    e_vec = ((v_mag^2 - mu_val / r_mag) * r_vec - dot(r_vec, v_vec) * v_vec) / mu_val
    e = norm(e_vec)

    # Specific energy
    energy = v_mag^2 / 2 - mu_val / r_mag

    # Semi-major axis
    if abs(e - 1.0) > 1e-10
        a = -mu_val / (2 * energy)
    else
        a = Inf  # Parabolic
    end

    # Inclination
    i = acos(h[3] / h_mag)

    # RAAN
    if n_mag > 1e-10
        Omega = acos(n[1] / n_mag)
        if n[2] < 0
            Omega = 2π - Omega
        end
    else
        Omega = 0.0
    end

    # Argument of periapsis
    if n_mag > 1e-10 && e > 1e-10
        omega = acos(dot(n, e_vec) / (n_mag * e))
        if e_vec[3] < 0
            omega = 2π - omega
        end
    else
        omega = 0.0
    end

    # True anomaly
    if e > 1e-10
        nu = acos(dot(e_vec, r_vec) / (e * r_mag))
        if dot(r_vec, v_vec) < 0
            nu = 2π - nu
        end
    else
        nu = 0.0
    end

    return (
        a = a * 1u"m",
        e = e,
        i = i,
        Omega = Omega,
        omega = omega,
        nu = nu
    )
end

function get_ephemeris_impl(inputs::Dict{Symbol, Any})
    body = inputs[:body]

    # Use body database for approximate positions
    body_data = get_body(body)
    if body_data === nothing
        error("Unknown body: $body")
    end

    # For simplicity, return mean orbital position
    # Full implementation would use SPICE or JPL Horizons

    if body_data.semi_major_axis !== nothing
        a = body_data.semi_major_axis
        e = body_data.eccentricity
        mu_parent = body_data.parent == :sun ? Constants.mu_sun : Constants.mu_earth

        # Approximate position (at perihelion for simplicity)
        r = ustrip(u"m", a) * (1 - e)
        v = sqrt(ustrip(u"m^3/s^2", mu_parent) * (2/r - 1/ustrip(u"m", a)))

        return (
            position = [r, 0.0, 0.0] * 1u"m",
            velocity = [0.0, v, 0.0] * 1u"m/s",
            body = body,
            frame = :ICRF,
            epoch = "J2000"
        )
    else
        # Sun or other central body
        return (
            position = [0.0, 0.0, 0.0] * 1u"m",
            velocity = [0.0, 0.0, 0.0] * 1u"m/s",
            body = body,
            frame = :ICRF,
            epoch = "J2000"
        )
    end
end

function convert_units_impl(inputs::Dict{Symbol, Any})
    value = inputs[:value]
    target = inputs[:target_units]

    return uconvert(target, value)
end
