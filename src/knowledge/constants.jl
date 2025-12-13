"""
Physical constants for the agentic engine.
"""

using Unitful
using PhysicalConstants.CODATA2018

"""
Fundamental physical constants.
"""
module Constants

using Unitful
using PhysicalConstants.CODATA2018: c_0, G, h, ħ, k_B, N_A, R, ε_0, μ_0

# Speed of light
const c = c_0

# Gravitational constant
const G_const = G

# Planck constants
const h_planck = h
const hbar = ħ

# Boltzmann constant
const k_B_const = k_B

# Avogadro's number
const N_A_const = N_A

# Gas constant
const R_gas = R

# Vacuum permittivity and permeability
const epsilon_0 = ε_0
const mu_0 = μ_0

# Standard gravity
const g_0 = 9.80665u"m/s^2"

# Stefan-Boltzmann constant
const sigma_SB = 5.670374419e-8u"W/(m^2*K^4)"

# Astronomical constants
const AU = 1.495978707e11u"m"           # Astronomical unit
const pc = 3.0856775814913673e16u"m"    # Parsec
const ly = 9.4607304725808e15u"m"       # Light year

# Solar constants
const M_sun = 1.98892e30u"kg"           # Solar mass
const R_sun = 6.96e8u"m"                # Solar radius
const L_sun = 3.828e26u"W"              # Solar luminosity
const T_sun = 5778u"K"                  # Solar effective temperature

# Earth constants
const M_earth = 5.9722e24u"kg"          # Earth mass
const R_earth = 6.371e6u"m"             # Earth mean radius
const R_earth_eq = 6.378137e6u"m"       # Earth equatorial radius
const g_earth = 9.80665u"m/s^2"         # Standard gravity

# Gravitational parameters (GM)
const mu_sun = 1.32712440018e20u"m^3/s^2"
const mu_earth = 3.986004418e14u"m^3/s^2"
const mu_moon = 4.9028695e12u"m^3/s^2"
const mu_mars = 4.282837e13u"m^3/s^2"
const mu_jupiter = 1.26686534e17u"m^3/s^2"
const mu_saturn = 3.7931187e16u"m^3/s^2"
const mu_venus = 3.24859e14u"m^3/s^2"
const mu_mercury = 2.2032e13u"m^3/s^2"

# Orbital mechanics
const J2_earth = 1.08263e-3             # Earth J2 oblateness

end # module Constants

# Re-export for convenience
using .Constants

export Constants
