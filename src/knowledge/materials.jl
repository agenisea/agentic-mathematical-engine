"""
Material properties for physics simulations.
"""

using Unitful

"""
    Material

Physical properties of a material.
"""
struct Material
    name::String
    density::typeof(1.0u"kg/m^3")
    specific_heat::typeof(1.0u"J/(kg*K)")
    thermal_conductivity::typeof(1.0u"W/(m*K)")
    electrical_conductivity::Union{typeof(1.0u"S/m"), Nothing}
    emissivity::Float64
    melting_point::Union{typeof(1.0u"K"), Nothing}
    boiling_point::Union{typeof(1.0u"K"), Nothing}
end

"""
Common materials database.
"""
const MATERIALS = Dict{Symbol, Material}(
    :aluminum => Material(
        "Aluminum",
        2700.0u"kg/m^3",
        897.0u"J/(kg*K)",
        237.0u"W/(m*K)",
        3.77e7u"S/m",
        0.04,
        933.47u"K",
        2792.0u"K"
    ),

    :copper => Material(
        "Copper",
        8960.0u"kg/m^3",
        385.0u"J/(kg*K)",
        401.0u"W/(m*K)",
        5.96e7u"S/m",
        0.03,
        1357.77u"K",
        2835.0u"K"
    ),

    :steel => Material(
        "Steel (Carbon)",
        7850.0u"kg/m^3",
        490.0u"J/(kg*K)",
        50.2u"W/(m*K)",
        6.99e6u"S/m",
        0.3,
        1644.0u"K",
        3134.0u"K"
    ),

    :titanium => Material(
        "Titanium",
        4506.0u"kg/m^3",
        523.0u"J/(kg*K)",
        21.9u"W/(m*K)",
        2.38e6u"S/m",
        0.2,
        1941.0u"K",
        3560.0u"K"
    ),

    :water => Material(
        "Water",
        997.0u"kg/m^3",
        4186.0u"J/(kg*K)",
        0.6065u"W/(m*K)",
        5.5e-6u"S/m",
        0.96,
        273.15u"K",
        373.15u"K"
    ),

    :air => Material(
        "Air (STP)",
        1.225u"kg/m^3",
        1006.0u"J/(kg*K)",
        0.0262u"W/(m*K)",
        nothing,
        0.0,
        nothing,
        nothing
    ),

    :carbon_fiber => Material(
        "Carbon Fiber Composite",
        1600.0u"kg/m^3",
        710.0u"J/(kg*K)",
        7.0u"W/(m*K)",
        nothing,
        0.85,
        nothing,
        nothing
    ),

    :kapton => Material(
        "Kapton (Polyimide)",
        1420.0u"kg/m^3",
        1090.0u"J/(kg*K)",
        0.12u"W/(m*K)",
        nothing,
        0.8,
        nothing,  # Doesn't melt, decomposes
        nothing
    ),

    :silicon => Material(
        "Silicon",
        2329.0u"kg/m^3",
        712.0u"J/(kg*K)",
        148.0u"W/(m*K)",
        1.56e-3u"S/m",
        0.65,
        1687.0u"K",
        3538.0u"K"
    ),
)

"""Get a material by name."""
function get_material(name::Symbol)::Union{Material, Nothing}
    get(MATERIALS, name, nothing)
end

"""Get thermal diffusivity of a material."""
function thermal_diffusivity(mat::Material)
    mat.thermal_conductivity / (mat.density * mat.specific_heat)
end

"""List all available materials."""
function list_materials()::Vector{Symbol}
    collect(keys(MATERIALS))
end

export Material, MATERIALS
export get_material, thermal_diffusivity, list_materials
