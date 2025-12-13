"""
Verification tools for validating computation results.
"""

using LinearAlgebra
using Unitful

"""Register all verification tools."""
function register_verification_tools!()
    # Check units tool
    register_tool!(ToolDefinition(
        :check_units,
        "Verify dimensional consistency of expression",
        VERIFICATION,
        [
            ParameterDef(:expression, Any, true, "Expression or result to check"),
            ParameterDef(:expected_units, Any, false, "Expected units"),
        ],
        ReturnDef(Any, "Verification result"),
        Function[],
        Function[],
        INSTANT,
        false,
        false,
        check_units_impl
    ))

    # Check conservation tool
    register_tool!(ToolDefinition(
        :check_conservation,
        "Verify conservation law is satisfied",
        VERIFICATION,
        [
            ParameterDef(:quantity, Symbol, true, "Conserved quantity"),
            ParameterDef(:initial, Any, true, "Initial value"),
            ParameterDef(:final, Any, true, "Final value"),
            ParameterDef(:tolerance, Float64, false, "Relative tolerance", Function[], 0.01),
        ],
        ReturnDef(Any, "Verification result"),
        Function[],
        Function[],
        INSTANT,
        false,
        false,
        check_conservation_impl
    ))

    # Numerical verify tool
    register_tool!(ToolDefinition(
        :numerical_verify,
        "Verify symbolic result by numerical evaluation",
        VERIFICATION,
        [
            ParameterDef(:symbolic_result, Any, true, "Symbolic expression"),
            ParameterDef(:expected_function, Function, true, "Expected numerical function"),
            ParameterDef(:test_points, Vector, true, "Points to test"),
            ParameterDef(:tolerance, Float64, false, "Tolerance", Function[], 1e-6),
        ],
        ReturnDef(Any, "Verification result"),
        Function[],
        Function[],
        FAST,
        false,
        false,
        numerical_verify_impl
    ))

    # Check bounds tool
    register_tool!(ToolDefinition(
        :check_bounds,
        "Verify result is within physical bounds",
        VERIFICATION,
        [
            ParameterDef(:value, Any, true, "Value to check"),
            ParameterDef(:lower, Any, false, "Lower bound"),
            ParameterDef(:upper, Any, false, "Upper bound"),
            ParameterDef(:physical_context, Symbol, false, "Context for automatic bounds"),
        ],
        ReturnDef(Any, "Verification result"),
        Function[],
        Function[],
        INSTANT,
        false,
        false,
        check_bounds_impl
    ))

    # Compare with reference tool
    register_tool!(ToolDefinition(
        :compare_with_reference,
        "Compare result against known reference value",
        VERIFICATION,
        [
            ParameterDef(:computed, Any, true, "Computed value"),
            ParameterDef(:reference, Any, true, "Reference value"),
            ParameterDef(:source, String, false, "Reference source"),
            ParameterDef(:tolerance, Float64, false, "Tolerance", Function[], 0.05),
        ],
        ReturnDef(Any, "Verification result"),
        Function[],
        Function[],
        INSTANT,
        false,
        false,
        compare_reference_impl
    ))

    # Check symmetry tool
    register_tool!(ToolDefinition(
        :check_symmetry,
        "Verify matrix symmetry properties",
        VERIFICATION,
        [
            ParameterDef(:matrix, Matrix, true, "Matrix to check"),
            ParameterDef(:symmetry_type, Symbol, true, "Type: :symmetric, :antisymmetric, :hermitian"),
            ParameterDef(:tolerance, Float64, false, "Tolerance", Function[], 1e-10),
        ],
        ReturnDef(Any, "Verification result"),
        Function[],
        Function[],
        INSTANT,
        false,
        false,
        check_symmetry_impl
    ))

    # Check eigenvalue property tool
    register_tool!(ToolDefinition(
        :check_eigenvalue_property,
        "Verify A*v = lambda*v for eigenvalue/eigenvector pair",
        VERIFICATION,
        [
            ParameterDef(:matrix, Matrix, true, "Matrix A"),
            ParameterDef(:eigenvalue, Number, true, "Eigenvalue lambda"),
            ParameterDef(:eigenvector, Vector, true, "Eigenvector v"),
            ParameterDef(:tolerance, Float64, false, "Tolerance", Function[], 1e-10),
        ],
        ReturnDef(Any, "Verification result"),
        Function[],
        Function[],
        INSTANT,
        false,
        false,
        check_eigen_impl
    ))
end

# Implementation functions

function check_units_impl(inputs::Dict{Symbol, Any})
    expr = inputs[:expression]
    expected = get(inputs, :expected_units, nothing)

    # Check if expression has units
    if !has_units(expr)
        if expected === nothing
            return (
                passed = true,
                method = :units,
                details = "Expression is dimensionless (no units expected)"
            )
        else
            return (
                passed = false,
                method = :units,
                details = "Expression has no units but expected $(expected)"
            )
        end
    end

    # Get dimension of expression
    actual_dim = dimension(expr)

    if expected !== nothing
        expected_dim = dimension(1.0 * expected)
        if actual_dim == expected_dim
            return (
                passed = true,
                method = :units,
                details = "Units match expected dimension"
            )
        else
            return (
                passed = false,
                method = :units,
                details = "Dimension mismatch: got $(actual_dim), expected $(expected_dim)"
            )
        end
    end

    # Just check for validity
    return (
        passed = true,
        method = :units,
        details = "Expression has valid units: $(unit(expr))"
    )
end

function check_conservation_impl(inputs::Dict{Symbol, Any})
    quantity = inputs[:quantity]
    initial = inputs[:initial]
    final = inputs[:final]
    tolerance = get(inputs, :tolerance, 0.01)

    # Strip units if present
    init_val = has_units(initial) ? ustrip(initial) : initial
    final_val = has_units(final) ? ustrip(final) : final

    if init_val == 0
        deviation = abs(final_val)
    else
        deviation = abs(final_val - init_val) / abs(init_val)
    end

    passed = deviation <= tolerance

    return (
        passed = passed,
        method = :conservation,
        quantity = quantity,
        initial = initial,
        final = final,
        relative_deviation = deviation,
        tolerance = tolerance,
        details = passed ?
            "$quantity conserved (deviation: $(round(deviation * 100, digits=4))%)" :
            "$quantity NOT conserved (deviation: $(round(deviation * 100, digits=4))%)"
    )
end

function numerical_verify_impl(inputs::Dict{Symbol, Any})
    symbolic = inputs[:symbolic_result]
    expected = inputs[:expected_function]
    test_points = inputs[:test_points]
    tolerance = get(inputs, :tolerance, 1e-6)

    max_error = 0.0
    worst_point = nothing

    for point in test_points
        try
            sym_val = symbolic isa Function ? symbolic(point) : symbolic
            num_val = expected(point)

            error = abs(sym_val - num_val)
            if num_val != 0
                error /= abs(num_val)
            end

            if error > max_error
                max_error = error
                worst_point = point
            end
        catch e
            return (
                passed = false,
                method = :numerical,
                details = "Evaluation error at point $point: $e",
                max_error = Inf
            )
        end
    end

    passed = max_error <= tolerance

    return (
        passed = passed,
        method = :numerical,
        max_error = max_error,
        worst_point = worst_point,
        num_points_tested = length(test_points),
        tolerance = tolerance,
        details = passed ?
            "Numerical verification passed (max error: $(max_error))" :
            "Numerical verification failed (max error: $(max_error) at $(worst_point))"
    )
end

function check_bounds_impl(inputs::Dict{Symbol, Any})
    value = inputs[:value]
    lower = get(inputs, :lower, nothing)
    upper = get(inputs, :upper, nothing)
    context = get(inputs, :physical_context, nothing)

    # Extract numeric value
    val = has_units(value) ? ustrip(value) : value

    # Automatic bounds from context
    if context !== nothing && lower === nothing && upper === nothing
        if context == :probability
            lower, upper = 0.0, 1.0
        elseif context == :mass
            lower = 0.0
        elseif context == :energy
            lower = 0.0
        elseif context == :velocity
            upper = 299792458.0  # Speed of light
        elseif context == :temperature
            lower = 0.0
        end
    end

    # Check bounds
    lower_ok = lower === nothing || val >= lower
    upper_ok = upper === nothing || val <= upper

    passed = lower_ok && upper_ok

    details = if passed
        "Value $(val) is within bounds"
    elseif !lower_ok
        "Value $(val) is below lower bound $(lower)"
    else
        "Value $(val) exceeds upper bound $(upper)"
    end

    return (
        passed = passed,
        method = :bounds,
        value = value,
        lower_bound = lower,
        upper_bound = upper,
        details = details
    )
end

function compare_reference_impl(inputs::Dict{Symbol, Any})
    computed = inputs[:computed]
    reference = inputs[:reference]
    source = get(inputs, :source, "unknown")
    tolerance = get(inputs, :tolerance, 0.05)

    # Convert to same units if possible
    comp_val = has_units(computed) ? ustrip(computed) : computed
    ref_val = has_units(reference) ? ustrip(reference) : reference

    if ref_val == 0
        rel_error = abs(comp_val)
    else
        rel_error = abs(comp_val - ref_val) / abs(ref_val)
    end

    passed = rel_error <= tolerance

    return (
        passed = passed,
        method = :reference,
        computed = computed,
        reference = reference,
        relative_error = rel_error,
        tolerance = tolerance,
        source = source,
        details = passed ?
            "Matches reference from $source (error: $(round(rel_error * 100, digits=2))%)" :
            "Differs from reference ($source) by $(round(rel_error * 100, digits=2))%"
    )
end

function check_symmetry_impl(inputs::Dict{Symbol, Any})
    A = Float64.(inputs[:matrix])
    sym_type = inputs[:symmetry_type]
    tol = get(inputs, :tolerance, 1e-10)

    n = size(A, 1)
    max_diff = 0.0

    if sym_type == :symmetric
        for i in 1:n, j in 1:n
            max_diff = max(max_diff, abs(A[i,j] - A[j,i]))
        end
        passed = max_diff <= tol
        details = passed ? "Matrix is symmetric" : "Matrix is NOT symmetric (max diff: $max_diff)"

    elseif sym_type == :antisymmetric
        for i in 1:n, j in 1:n
            max_diff = max(max_diff, abs(A[i,j] + A[j,i]))
        end
        passed = max_diff <= tol
        details = passed ? "Matrix is antisymmetric" : "Matrix is NOT antisymmetric (max diff: $max_diff)"

    elseif sym_type == :hermitian
        for i in 1:n, j in 1:n
            max_diff = max(max_diff, abs(A[i,j] - conj(A[j,i])))
        end
        passed = max_diff <= tol
        details = passed ? "Matrix is Hermitian" : "Matrix is NOT Hermitian (max diff: $max_diff)"

    else
        return (passed = false, method = :symmetry, details = "Unknown symmetry type: $sym_type")
    end

    return (
        passed = passed,
        method = :symmetry,
        symmetry_type = sym_type,
        max_deviation = max_diff,
        tolerance = tol,
        details = details
    )
end

function check_eigen_impl(inputs::Dict{Symbol, Any})
    A = Float64.(inputs[:matrix])
    lambda = inputs[:eigenvalue]
    v = Float64.(inputs[:eigenvector])
    tol = get(inputs, :tolerance, 1e-10)

    # Compute A*v and lambda*v
    Av = A * v
    lv = lambda * v

    # Normalize comparison
    residual = norm(Av - lv) / max(norm(Av), norm(lv), 1.0)

    passed = residual <= tol

    return (
        passed = passed,
        method = :eigenvalue,
        eigenvalue = lambda,
        residual = residual,
        tolerance = tol,
        details = passed ?
            "Eigenvalue equation satisfied (residual: $residual)" :
            "Eigenvalue equation NOT satisfied (residual: $residual)"
    )
end
