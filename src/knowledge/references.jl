"""
Reference values for verification.
"""

using Unitful

"""
    ReferenceValue

A known reference value for verification.
"""
struct ReferenceValue
    name::String
    value::Any
    uncertainty::Union{Float64, Nothing}  # Relative uncertainty
    source::String
    year::Int
end

"""
Reference values database.
"""
const REFERENCE_VALUES = Dict{Symbol, ReferenceValue}(
    # Orbital mechanics
    :earth_mars_hohmann_dv => ReferenceValue(
        "Earth-Mars Hohmann Transfer Δv",
        5.59u"km/s",
        0.01,
        "NASA Mars Fact Sheet",
        2021
    ),

    :earth_escape_velocity => ReferenceValue(
        "Earth Escape Velocity",
        11.186u"km/s",
        0.001,
        "NASA Earth Fact Sheet",
        2021
    ),

    :leo_circular_velocity => ReferenceValue(
        "LEO Circular Velocity (400 km)",
        7.67u"km/s",
        0.01,
        "Orbital mechanics standard",
        2020
    ),

    :geo_radius => ReferenceValue(
        "Geostationary Orbit Radius",
        42164.0u"km",
        0.001,
        "ITU Radio Regulations",
        2020
    ),

    :leo_to_geo_dv => ReferenceValue(
        "LEO to GEO Hohmann Δv",
        3.93u"km/s",
        0.01,
        "Wertz, Space Mission Analysis and Design",
        2011
    ),

    # Astrophysics
    :hubble_constant => ReferenceValue(
        "Hubble Constant",
        67.4u"km/s/Mpc",
        0.007,
        "Planck Collaboration 2018",
        2018
    ),

    :cmb_temperature => ReferenceValue(
        "CMB Temperature",
        2.7255u"K",
        0.0002,
        "COBE/FIRAS",
        2009
    ),

    :solar_luminosity => ReferenceValue(
        "Solar Luminosity",
        3.828e26u"W",
        0.001,
        "IAU 2015 Resolution B3",
        2015
    ),

    # Physics
    :electron_mass => ReferenceValue(
        "Electron Mass",
        9.1093837015e-31u"kg",
        3e-10,
        "CODATA 2018",
        2018
    ),

    :proton_mass => ReferenceValue(
        "Proton Mass",
        1.67262192369e-27u"kg",
        3e-10,
        "CODATA 2018",
        2018
    ),

    :fine_structure_constant => ReferenceValue(
        "Fine Structure Constant",
        7.2973525693e-3,
        1.5e-10,
        "CODATA 2018",
        2018
    ),

    # Rocket propulsion
    :rl10_isp => ReferenceValue(
        "RL-10 Specific Impulse (vacuum)",
        465.5u"s",
        0.005,
        "Aerojet Rocketdyne RL10 datasheet",
        2020
    ),

    :merlin_1d_isp_vac => ReferenceValue(
        "Merlin 1D Specific Impulse (vacuum)",
        311u"s",
        0.01,
        "SpaceX",
        2019
    ),

    :raptor_isp_vac => ReferenceValue(
        "Raptor Specific Impulse (vacuum)",
        380u"s",
        0.02,
        "SpaceX estimates",
        2023
    ),
)

"""Get a reference value by key."""
function get_reference(key::Symbol)::Union{ReferenceValue, Nothing}
    get(REFERENCE_VALUES, key, nothing)
end

"""
Compare a computed value against a reference.
Returns (matches, relative_error).
"""
function compare_to_reference(computed, key::Symbol; tolerance::Float64=0.05)
    ref = get_reference(key)
    if ref === nothing
        return (nothing, nothing, "Reference not found")
    end

    # Convert to same units if applicable
    try
        ref_val = ref.value
        if typeof(computed) != typeof(ref_val)
            computed = uconvert(unit(ref_val), computed)
        end

        rel_error = abs(ustrip(computed) - ustrip(ref_val)) / abs(ustrip(ref_val))
        matches = rel_error <= tolerance

        return (matches, rel_error, ref.source)
    catch e
        return (nothing, nothing, "Unit conversion error: $e")
    end
end

"""List all reference value keys."""
function list_references()::Vector{Symbol}
    collect(keys(REFERENCE_VALUES))
end

export ReferenceValue, REFERENCE_VALUES
export get_reference, compare_to_reference, list_references
