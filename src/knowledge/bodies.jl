"""
Celestial body data for the agentic engine.
"""

using Unitful

"""
    CelestialBody

Data for a celestial body.
"""
struct CelestialBody
    name::Symbol
    mass::typeof(1.0u"kg")
    radius::typeof(1.0u"m")
    mu::typeof(1.0u"m^3/s^2")           # Gravitational parameter
    semi_major_axis::Union{typeof(1.0u"m"), Nothing}
    eccentricity::Union{Float64, Nothing}
    inclination::Union{typeof(1.0u"°"), Nothing}
    period::Union{typeof(1.0u"s"), Nothing}
    rotation_period::Union{typeof(1.0u"s"), Nothing}
    albedo::Union{Float64, Nothing}
    parent::Union{Symbol, Nothing}
end

"""
Solar system body database.
"""
const SOLAR_SYSTEM_BODIES = Dict{Symbol, CelestialBody}(
    :sun => CelestialBody(
        :sun,
        1.98892e30u"kg",
        6.96e8u"m",
        1.32712440018e20u"m^3/s^2",
        nothing, nothing, nothing, nothing,
        25.05u"d",
        nothing,
        nothing
    ),

    :mercury => CelestialBody(
        :mercury,
        3.301e23u"kg",
        2.4397e6u"m",
        2.2032e13u"m^3/s^2",
        5.790905e10u"m",
        0.20563,
        7.00u"°",
        87.969u"d",
        58.646u"d",
        0.088,
        :sun
    ),

    :venus => CelestialBody(
        :venus,
        4.8675e24u"kg",
        6.0518e6u"m",
        3.24859e14u"m^3/s^2",
        1.08208e11u"m",
        0.00677,
        3.39u"°",
        224.701u"d",
        -243.025u"d",  # Retrograde
        0.76,
        :sun
    ),

    :earth => CelestialBody(
        :earth,
        5.9722e24u"kg",
        6.371e6u"m",
        3.986004418e14u"m^3/s^2",
        1.49598023e11u"m",
        0.0167086,
        0.00005u"°",
        365.256u"d",
        0.99726968u"d",
        0.306,
        :sun
    ),

    :moon => CelestialBody(
        :moon,
        7.342e22u"kg",
        1.7374e6u"m",
        4.9028695e12u"m^3/s^2",
        3.844e8u"m",
        0.0549,
        5.145u"°",
        27.322u"d",
        27.322u"d",  # Tidally locked
        0.136,
        :earth
    ),

    :mars => CelestialBody(
        :mars,
        6.4171e23u"kg",
        3.3895e6u"m",
        4.282837e13u"m^3/s^2",
        2.27939366e11u"m",
        0.0934,
        1.85u"°",
        686.980u"d",
        1.02595675u"d",
        0.25,
        :sun
    ),

    :jupiter => CelestialBody(
        :jupiter,
        1.8982e27u"kg",
        6.9911e7u"m",
        1.26686534e17u"m^3/s^2",
        7.78479e11u"m",
        0.0489,
        1.303u"°",
        4332.59u"d",
        0.41354u"d",
        0.503,
        :sun
    ),

    :saturn => CelestialBody(
        :saturn,
        5.6834e26u"kg",
        5.8232e7u"m",
        3.7931187e16u"m^3/s^2",
        1.43353e12u"m",
        0.0565,
        2.485u"°",
        10759.22u"d",
        0.44401u"d",
        0.342,
        :sun
    ),

    :uranus => CelestialBody(
        :uranus,
        8.6810e25u"kg",
        2.5362e7u"m",
        5.793939e15u"m^3/s^2",
        2.87504e12u"m",
        0.04717,
        0.773u"°",
        30688.5u"d",
        -0.71833u"d",  # Retrograde
        0.300,
        :sun
    ),

    :neptune => CelestialBody(
        :neptune,
        1.02413e26u"kg",
        2.4622e7u"m",
        6.836529e15u"m^3/s^2",
        4.50439e12u"m",
        0.008678,
        1.77u"°",
        60182u"d",
        0.6713u"d",
        0.290,
        :sun
    ),
)

"""Get a celestial body by name."""
function get_body(name::Symbol)::Union{CelestialBody, Nothing}
    get(SOLAR_SYSTEM_BODIES, name, nothing)
end

"""Get gravitational parameter for a body."""
function get_mu(name::Symbol)
    body = get_body(name)
    body === nothing ? nothing : body.mu
end

"""Get radius for a body."""
function get_radius(name::Symbol)
    body = get_body(name)
    body === nothing ? nothing : body.radius
end

"""Get mass for a body."""
function get_mass(name::Symbol)
    body = get_body(name)
    body === nothing ? nothing : body.mass
end

"""Get semi-major axis for a body."""
function get_sma(name::Symbol)
    body = get_body(name)
    body === nothing ? nothing : body.semi_major_axis
end

"""List all available bodies."""
function list_bodies()::Vector{Symbol}
    collect(keys(SOLAR_SYSTEM_BODIES))
end

"""Get all planets (excluding sun and moons)."""
function get_planets()::Vector{Symbol}
    planets = [:mercury, :venus, :earth, :mars, :jupiter, :saturn, :uranus, :neptune]
    filter(p -> haskey(SOLAR_SYSTEM_BODIES, p), planets)
end

export CelestialBody, SOLAR_SYSTEM_BODIES
export get_body, get_mu, get_radius, get_mass, get_sma, list_bodies, get_planets
