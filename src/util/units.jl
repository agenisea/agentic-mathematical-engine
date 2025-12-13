"""
Unit handling utilities.
"""

using Unitful
using UnitfulAstro
using Printf

# Common unit aliases
const km = u"km"
const m = u"m"
const s = u"s"
const kg = u"kg"
const K = u"K"
const AU = u"AU"
const yr = u"yr"
const day = u"d"

"""
    check_dimensions(value, expected_dim)

Check if a value has the expected dimensions.
"""
function check_dimensions(value, expected_dim)::Bool
    try
        dim = dimension(value)
        return dim == expected_dim
    catch
        return false
    end
end

"""
    convert_to_si(value)

Convert a unitful value to SI base units.
"""
function convert_to_si(value)
    uconvert(Unitful.NoUnits, value)
end

"""
    strip_units(value)

Remove units and return the numeric value.
"""
function strip_units(value)
    ustrip(value)
end

"""
    has_units(value)

Check if a value has units attached.
"""
function has_units(value)::Bool
    value isa Unitful.Quantity
end

"""
    ensure_units(value, units)

Ensure a value has the specified units, converting if necessary.
"""
function ensure_units(value, units)
    if has_units(value)
        return uconvert(units, value)
    else
        return value * units
    end
end

"""
    dimensionless(value)

Check if a value is dimensionless.
"""
function dimensionless(value)::Bool
    !has_units(value) || dimension(value) == Unitful.NoDims
end

"""
Common physical dimensions.
"""
const LENGTH = dimension(1u"m")
const TIME = dimension(1u"s")
const MASS = dimension(1u"kg")
const VELOCITY = dimension(1u"m/s")
const ACCELERATION = dimension(1u"m/s^2")
const FORCE = dimension(1u"N")
const ENERGY = dimension(1u"J")
const POWER = dimension(1u"W")
const TEMPERATURE = dimension(1u"K")

"""
    format_with_units(value; sigfigs=4)

Format a unitful value with appropriate precision.
"""
function format_with_units(value; sigfigs::Int=4)
    if !has_units(value)
        return string(round(value, sigdigits=sigfigs))
    end

    v = strip_units(value)
    u = unit(value)

    # Use scientific notation for very large or small values
    if abs(v) > 1e4 || (abs(v) < 1e-3 && v != 0)
        formatted = @sprintf("%.3e", v)
        return "$formatted $u"
    else
        return "$(round(v, sigdigits=sigfigs)) $u"
    end
end

# Export common conversions
export km, m, s, kg, K, AU, yr, day
export check_dimensions, convert_to_si, strip_units, has_units
export ensure_units, dimensionless, format_with_units
export LENGTH, TIME, MASS, VELOCITY, ACCELERATION, FORCE, ENERGY, POWER, TEMPERATURE
