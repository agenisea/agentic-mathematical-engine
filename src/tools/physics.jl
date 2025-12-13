"""
Physics tools for E&M, thermodynamics, fluids, and quantum mechanics.
"""

using LinearAlgebra
using Unitful

"""Register all physics tools."""
function register_physics_tools!()
    # Heat equation tool
    register_tool!(ToolDefinition(
        :solve_heat_equation,
        "Solve heat diffusion equation",
        PHYSICS,
        [
            ParameterDef(:initial_temperature, Function, true, "T(x,0)"),
            ParameterDef(:boundary_conditions, Dict, true, "Boundary conditions"),
            ParameterDef(:thermal_diffusivity, Any, true, "Thermal diffusivity alpha"),
            ParameterDef(:domain, Tuple, true, "Spatial domain (x_min, x_max)"),
            ParameterDef(:time_span, Tuple, true, "Time interval (t0, tf)"),
            ParameterDef(:nx, Int, false, "Spatial grid points", Function[], 100),
        ],
        ReturnDef(Any, "T(x,t) solution"),
        Function[],
        Function[],
        MODERATE,
        false,
        true,
        solve_heat_impl
    ))

    # Stefan-Boltzmann tool
    register_tool!(ToolDefinition(
        :stefan_boltzmann,
        "Compute thermal radiation",
        PHYSICS,
        [
            ParameterDef(:temperature, Any, true, "Surface temperature"),
            ParameterDef(:emissivity, Float64, false, "Surface emissivity", Function[], 1.0),
            ParameterDef(:area, Any, false, "Surface area"),
        ],
        ReturnDef(Any, "Radiated power"),
        Function[],
        Function[],
        INSTANT,
        false,
        false,
        stefan_boltzmann_impl
    ))

    # Shock relations tool
    register_tool!(ToolDefinition(
        :shock_relations,
        "Compute normal shock relations",
        PHYSICS,
        [
            ParameterDef(:mach_upstream, Float64, true, "Upstream Mach number"),
            ParameterDef(:gamma, Float64, false, "Specific heat ratio", Function[], 1.4),
        ],
        ReturnDef(Any, "Downstream conditions"),
        [inputs -> inputs[:mach_upstream] > 1],
        Function[],
        INSTANT,
        false,
        false,
        shock_relations_impl
    ))

    # Quantum harmonic oscillator tool
    register_tool!(ToolDefinition(
        :quantum_harmonic_oscillator,
        "Solve quantum harmonic oscillator",
        PHYSICS,
        [
            ParameterDef(:omega, Any, true, "Angular frequency"),
            ParameterDef(:mass, Any, true, "Particle mass"),
            ParameterDef(:n_states, Int, false, "Number of energy levels", Function[], 10),
        ],
        ReturnDef(Any, "Energy levels and wavefunctions"),
        Function[],
        Function[],
        FAST,
        false,
        true,
        qho_impl
    ))

    # Coulomb potential tool
    register_tool!(ToolDefinition(
        :coulomb_potential,
        "Compute Coulomb electric potential",
        PHYSICS,
        [
            ParameterDef(:charges, Vector, true, "Point charges (value, position)"),
            ParameterDef(:evaluation_points, Matrix, true, "Points to evaluate"),
        ],
        ReturnDef(Vector, "Potential at each point"),
        Function[],
        Function[],
        FAST,
        false,
        true,
        coulomb_impl
    ))

    # Doppler effect tool
    register_tool!(ToolDefinition(
        :doppler_effect,
        "Compute Doppler-shifted frequency",
        PHYSICS,
        [
            ParameterDef(:frequency_source, Any, true, "Source frequency"),
            ParameterDef(:velocity_source, Any, true, "Source velocity (positive = approaching)"),
            ParameterDef(:velocity_observer, Any, false, "Observer velocity", Function[], 0.0),
            ParameterDef(:wave_speed, Any, false, "Wave speed", Function[], 343.0),  # Sound in air
        ],
        ReturnDef(Any, "Observed frequency"),
        Function[],
        Function[],
        INSTANT,
        false,
        false,
        doppler_impl
    ))

    # Blackbody spectrum tool
    register_tool!(ToolDefinition(
        :blackbody_spectrum,
        "Compute Planck blackbody spectrum",
        PHYSICS,
        [
            ParameterDef(:temperature, Any, true, "Temperature"),
            ParameterDef(:wavelengths, Vector, false, "Wavelengths to evaluate"),
        ],
        ReturnDef(Any, "Spectral radiance B(lambda, T)"),
        Function[],
        Function[],
        FAST,
        false,
        true,
        blackbody_impl
    ))
end

# Physical constants
const sigma_sb = 5.670374419e-8  # W/(m^2 K^4) Stefan-Boltzmann
const k_B = 1.380649e-23         # J/K Boltzmann
const h_planck = 6.62607015e-34  # J s Planck
const c_light = 299792458.0      # m/s speed of light
const hbar = h_planck / (2π)

# Implementation functions

function solve_heat_impl(inputs::Dict{Symbol, Any})
    T0 = inputs[:initial_temperature]
    bcs = inputs[:boundary_conditions]
    alpha = ustrip(inputs[:thermal_diffusivity])
    x_min, x_max = inputs[:domain]
    t0, tf = inputs[:time_span]
    nx = get(inputs, :nx, 100)

    # Spatial grid
    dx = (x_max - x_min) / (nx - 1)
    x = range(x_min, x_max, length=nx)

    # Time step (stability condition)
    dt = 0.4 * dx^2 / alpha
    nt = ceil(Int, (tf - t0) / dt)
    dt = (tf - t0) / nt

    # Initial condition
    T = [T0(xi) for xi in x]

    # Time evolution using explicit finite difference
    T_history = [copy(T)]

    for _ in 1:nt
        T_new = copy(T)
        for i in 2:(nx-1)
            T_new[i] = T[i] + alpha * dt / dx^2 * (T[i+1] - 2*T[i] + T[i-1])
        end

        # Apply boundary conditions
        if haskey(bcs, :left)
            T_new[1] = bcs[:left]
        end
        if haskey(bcs, :right)
            T_new[end] = bcs[:right]
        end

        T = T_new
        push!(T_history, copy(T))
    end

    return (
        x = collect(x),
        t = range(t0, tf, length=nt+1),
        T = T_history,
        final_temperature = T
    )
end

function stefan_boltzmann_impl(inputs::Dict{Symbol, Any})
    T = ustrip(u"K", inputs[:temperature])
    eps = get(inputs, :emissivity, 1.0)
    A = get(inputs, :area, nothing)

    # Power per unit area
    q = eps * sigma_sb * T^4

    if A !== nothing
        A_val = ustrip(u"m^2", A)
        P = q * A_val
        return (
            power_density = q * 1u"W/m^2",
            total_power = P * 1u"W",
            temperature = T * 1u"K",
            emissivity = eps
        )
    else
        return (
            power_density = q * 1u"W/m^2",
            temperature = T * 1u"K",
            emissivity = eps
        )
    end
end

function shock_relations_impl(inputs::Dict{Symbol, Any})
    M1 = inputs[:mach_upstream]
    gamma = get(inputs, :gamma, 1.4)

    # Normal shock relations
    M2_sq = (1 + (gamma-1)/2 * M1^2) / (gamma * M1^2 - (gamma-1)/2)
    M2 = sqrt(M2_sq)

    # Pressure ratio
    p2_p1 = 1 + 2*gamma/(gamma+1) * (M1^2 - 1)

    # Density ratio
    rho2_rho1 = (gamma+1) * M1^2 / ((gamma-1) * M1^2 + 2)

    # Temperature ratio
    T2_T1 = p2_p1 / rho2_rho1

    # Stagnation pressure ratio
    p02_p01 = ((gamma+1)*M1^2/((gamma-1)*M1^2 + 2))^(gamma/(gamma-1)) *
              ((gamma+1)/(2*gamma*M1^2 - (gamma-1)))^(1/(gamma-1))

    return (
        mach_downstream = M2,
        pressure_ratio = p2_p1,
        density_ratio = rho2_rho1,
        temperature_ratio = T2_T1,
        stagnation_pressure_ratio = p02_p01,
        mach_upstream = M1,
        gamma = gamma
    )
end

function qho_impl(inputs::Dict{Symbol, Any})
    omega = ustrip(inputs[:omega])
    m = ustrip(inputs[:mass])
    n_states = get(inputs, :n_states, 10)

    # Energy levels: E_n = hbar * omega * (n + 1/2)
    energies = [hbar * omega * (n + 0.5) for n in 0:(n_states-1)]

    # Characteristic length
    x0 = sqrt(hbar / (m * omega))

    # Hermite polynomial wavefunctions (symbolic representation)
    wavefunctions = ["psi_$n(x) = N_$n * H_$n(x/x0) * exp(-x^2/(2*x0^2))"
                     for n in 0:(n_states-1)]

    return (
        energies = energies,
        energies_J = energies,
        energies_eV = energies / 1.602176634e-19,
        characteristic_length = x0,
        wavefunctions = wavefunctions,
        omega = omega,
        mass = m
    )
end

function coulomb_impl(inputs::Dict{Symbol, Any})
    charges = inputs[:charges]
    points = inputs[:evaluation_points]

    k_e = 8.9875517923e9  # Coulomb constant N m^2 / C^2

    n_points = size(points, 2)
    V = zeros(n_points)

    for (q, pos) in charges
        for i in 1:n_points
            r = norm(points[:, i] - pos)
            if r > 1e-10
                V[i] += k_e * q / r
            end
        end
    end

    return (
        potential = V,
        points = points,
        charges = charges
    )
end

function doppler_impl(inputs::Dict{Symbol, Any})
    f0 = ustrip(inputs[:frequency_source])
    v_s = ustrip(inputs[:velocity_source])
    v_o = ustrip(get(inputs, :velocity_observer, 0.0))
    c = ustrip(get(inputs, :wave_speed, 343.0))

    # Classical Doppler formula
    # f_observed = f_source * (c + v_observer) / (c - v_source)
    # Sign convention: positive velocity = moving toward each other

    f_observed = f0 * (c + v_o) / (c - v_s)

    return (
        observed_frequency = f_observed,
        source_frequency = f0,
        frequency_shift = f_observed - f0,
        redshift = (f0 - f_observed) / f_observed,
        relative_velocity = v_s - v_o
    )
end

function blackbody_impl(inputs::Dict{Symbol, Any})
    T = ustrip(u"K", inputs[:temperature])

    # Default wavelength range: UV to IR
    if haskey(inputs, :wavelengths)
        wavelengths = ustrip.(u"m", inputs[:wavelengths])
    else
        # Generate default wavelength range
        wavelengths = 10 .^ range(-8, -4, length=100)  # 10nm to 100um
    end

    # Planck function: B(lambda, T) = 2hc^2/lambda^5 * 1/(exp(hc/lambda*k*T) - 1)
    function planck(lambda, T)
        x = h_planck * c_light / (lambda * k_B * T)
        if x > 700  # Prevent overflow
            return 0.0
        end
        return 2 * h_planck * c_light^2 / lambda^5 / (exp(x) - 1)
    end

    B = [planck(lam, T) for lam in wavelengths]

    # Wien's displacement law: lambda_max = b/T
    b_wien = 2.897771955e-3  # m K
    lambda_peak = b_wien / T

    return (
        wavelengths = wavelengths,
        spectral_radiance = B,
        peak_wavelength = lambda_peak,
        temperature = T,
        total_power = sigma_sb * T^4  # Per unit area
    )
end
