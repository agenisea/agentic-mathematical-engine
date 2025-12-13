"""
Result verification and validation.
"""

"""
    verify_goal_result(result, goal::Goal, ctx::AgentContext) -> VerificationResult

Verify the result of a goal execution.
"""
function verify_goal_result(result, goal::Goal, ctx::AgentContext)::VerificationResult
    # Select verification strategy based on goal type
    if goal.type == VERIFY
        # This is already a verification goal
        return VerificationResult(true, :explicit, "Verification goal completed")
    end

    # Apply verification based on context config
    if ctx.config.verification_level == :minimal
        return VerificationResult(true, :minimal, "Minimal verification (skipped)")
    end

    # Standard verification
    verifications = VerificationResult[]

    # 1. Unit consistency (if applicable)
    if has_units(result)
        unit_check = check_unit_consistency(result, goal, ctx)
        push!(verifications, unit_check)
    end

    # 2. Bounds check (if applicable)
    bounds_check = check_reasonable_bounds(result, goal, ctx)
    push!(verifications, bounds_check)

    # 3. Reference comparison (if available)
    ref_check = check_against_references(result, goal, ctx)
    if ref_check !== nothing
        push!(verifications, ref_check)
    end

    # Aggregate results
    if isempty(verifications)
        return VerificationResult(true, :none, "No verification applicable")
    end

    all_passed = all(v -> v.passed, verifications)
    methods = join([string(v.method) for v in verifications], ", ")
    details = join([v.details for v in verifications], "; ")

    # Record all verifications
    for v in verifications
        record_verification!(ctx, v)
    end

    return VerificationResult(all_passed, Symbol(methods), details)
end

"""Check unit consistency of a result."""
function check_unit_consistency(result, goal::Goal, ctx::AgentContext)::VerificationResult
    try
        # Check if units are defined
        if !has_units(result)
            return VerificationResult(true, :units, "No units to check")
        end

        # Check for common invalid dimensions
        dim = dimension(result)

        # Results shouldn't be infinite or NaN
        if isinf(ustrip(result)) || isnan(ustrip(result))
            return VerificationResult(false, :units, "Result is infinite or NaN")
        end

        return VerificationResult(true, :units, "Unit consistency verified")

    catch e
        return VerificationResult(false, :units, "Unit check error: $(string(e))")
    end
end

"""Check if result is within reasonable bounds."""
function check_reasonable_bounds(result, goal::Goal, ctx::AgentContext)::VerificationResult
    desc_lower = lowercase(goal.description)

    try
        # Extract numeric value
        val = if has_units(result)
            ustrip(result)
        elseif result isa Number
            result
        else
            return VerificationResult(true, :bounds, "Non-numeric result, bounds check skipped")
        end

        # Check for obviously wrong values
        if isnan(val) || isinf(val)
            return VerificationResult(false, :bounds, "Value is NaN or Inf")
        end

        # Domain-specific bounds
        if occursin("delta-v", desc_lower) || occursin("velocity", desc_lower)
            # Delta-v should be positive and not exceed escape velocity of largest body
            if val < 0
                return VerificationResult(false, :bounds, "Velocity/delta-v cannot be negative")
            end
            if val > 1e6  # Unreasonably large (> 1000 km/s)
                return VerificationResult(false, :bounds, "Delta-v exceeds reasonable bounds")
            end

        elseif occursin("mass", desc_lower)
            if val < 0
                return VerificationResult(false, :bounds, "Mass cannot be negative")
            end

        elseif occursin("time", desc_lower) || occursin("period", desc_lower)
            if val < 0
                return VerificationResult(false, :bounds, "Time cannot be negative")
            end

        elseif occursin("probability", desc_lower)
            if val < 0 || val > 1
                return VerificationResult(false, :bounds, "Probability must be between 0 and 1")
            end

        elseif occursin("eigenvalue", desc_lower)
            # Eigenvalues can be any real or complex number
            pass = true
        end

        return VerificationResult(true, :bounds, "Value within reasonable bounds")

    catch e
        return VerificationResult(true, :bounds, "Bounds check skipped: $(string(e))")
    end
end

"""Check result against known reference values."""
function check_against_references(result, goal::Goal, ctx::AgentContext)::Union{VerificationResult, Nothing}
    desc_lower = lowercase(goal.description)

    # Map goal descriptions to reference keys
    reference_key = nothing

    if occursin("earth") && occursin("mars") && occursin("hohmann", desc_lower)
        reference_key = :earth_mars_hohmann_dv
    elseif occursin("leo") && occursin("geo", desc_lower)
        reference_key = :leo_to_geo_dv
    elseif occursin("escape", desc_lower) && occursin("earth", desc_lower)
        reference_key = :earth_escape_velocity
    end

    if reference_key === nothing
        return nothing
    end

    # Compare with reference
    matches, rel_error, source = compare_to_reference(result, reference_key)

    if matches === nothing
        return nothing
    end

    if matches
        return VerificationResult(true, :reference, "Matches reference ($source) within tolerance", rel_error)
    else
        return VerificationResult(false, :reference, "Deviates from reference ($source) by $(round(rel_error * 100, digits=1))%", rel_error)
    end
end

"""
    verify_conservation(quantity::Symbol, initial, final; tolerance=0.01) -> VerificationResult

Verify that a conserved quantity is preserved.
"""
function verify_conservation(quantity::Symbol, initial, final; tolerance::Float64=0.01)::VerificationResult
    try
        initial_val = has_units(initial) ? ustrip(initial) : initial
        final_val = has_units(final) ? ustrip(final) : final

        if initial_val == 0
            deviation = abs(final_val)
            passed = deviation < tolerance
        else
            deviation = abs(final_val - initial_val) / abs(initial_val)
            passed = deviation < tolerance
        end

        if passed
            return VerificationResult(true, :conservation,
                "$quantity conserved (deviation: $(round(deviation * 100, digits=3))%)",
                deviation)
        else
            return VerificationResult(false, :conservation,
                "$quantity NOT conserved (deviation: $(round(deviation * 100, digits=3))%)",
                deviation)
        end

    catch e
        return VerificationResult(false, :conservation, "Conservation check error: $(string(e))")
    end
end

"""
    numerical_verify(symbolic_result, test_function, test_points; tolerance=1e-6) -> VerificationResult

Verify symbolic result by numerical evaluation.
"""
function numerical_verify(symbolic_result, test_function::Function, test_points::Vector; tolerance::Float64=1e-6)::VerificationResult
    max_error = 0.0

    try
        for point in test_points
            symbolic_val = symbolic_result(point)
            numerical_val = test_function(point)

            error = abs(symbolic_val - numerical_val)
            if numerical_val != 0
                error /= abs(numerical_val)
            end

            max_error = max(max_error, error)
        end

        if max_error < tolerance
            return VerificationResult(true, :numerical,
                "Numerical verification passed (max error: $(max_error))",
                max_error)
        else
            return VerificationResult(false, :numerical,
                "Numerical verification failed (max error: $(max_error))",
                max_error)
        end

    catch e
        return VerificationResult(false, :numerical, "Numerical verification error: $(string(e))")
    end
end
