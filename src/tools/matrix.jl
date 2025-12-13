"""
Linear algebra and matrix tools.
"""

using LinearAlgebra

"""Register all matrix tools."""
function register_matrix_tools!()
    # Eigenvalues tool
    register_tool!(ToolDefinition(
        :eigenvalues,
        "Compute eigenvalues of matrix",
        MATRIX,
        [
            ParameterDef(:matrix, Matrix, true, "Square matrix"),
        ],
        ReturnDef(Vector, "Eigenvalues"),
        [inputs -> size(inputs[:matrix], 1) == size(inputs[:matrix], 2)],
        Function[],
        FAST,
        false,
        true,
        eigenvalues_impl
    ))

    # Eigenvectors tool
    register_tool!(ToolDefinition(
        :eigenvectors,
        "Compute eigenvectors of matrix",
        MATRIX,
        [
            ParameterDef(:matrix, Matrix, true, "Square matrix"),
            ParameterDef(:normalize, Bool, false, "Normalize eigenvectors", Function[], true),
        ],
        ReturnDef(Tuple, "(eigenvalues, eigenvectors)"),
        [inputs -> size(inputs[:matrix], 1) == size(inputs[:matrix], 2)],
        Function[],
        FAST,
        false,
        true,
        eigenvectors_impl
    ))

    # Decompose tool
    register_tool!(ToolDefinition(
        :decompose,
        "Compute matrix decomposition",
        MATRIX,
        [
            ParameterDef(:matrix, Matrix, true, "Matrix to decompose"),
            ParameterDef(:type, Symbol, true, "Decomposition type (:lu, :qr, :svd, :cholesky, :schur)"),
        ],
        ReturnDef(Any, "Decomposition factors"),
        Function[],
        Function[],
        FAST,
        true,  # Cholesky needs positive definite
        true,
        decompose_impl
    ))

    # Jacobian tool
    register_tool!(ToolDefinition(
        :jacobian,
        "Compute Jacobian matrix of vector function",
        MATRIX,
        [
            ParameterDef(:functions, Vector, true, "Vector of functions"),
            ParameterDef(:variables, Vector, true, "Variables"),
            ParameterDef(:point, Vector, false, "Evaluation point"),
        ],
        ReturnDef(Matrix, "Jacobian matrix"),
        Function[],
        Function[],
        FAST,
        false,
        true,
        jacobian_impl
    ))

    # Hessian tool
    register_tool!(ToolDefinition(
        :hessian,
        "Compute Hessian matrix of scalar function",
        MATRIX,
        [
            ParameterDef(:function, Any, true, "Scalar function"),
            ParameterDef(:variables, Vector, true, "Variables"),
            ParameterDef(:point, Vector, false, "Evaluation point"),
        ],
        ReturnDef(Matrix, "Hessian matrix"),
        Function[],
        Function[],
        FAST,
        false,
        true,
        hessian_impl
    ))

    # Solve linear system tool
    register_tool!(ToolDefinition(
        :solve_linear_system,
        "Solve Ax = b",
        MATRIX,
        [
            ParameterDef(:A, Matrix, true, "Coefficient matrix"),
            ParameterDef(:b, Vector, true, "Right-hand side"),
        ],
        ReturnDef(Vector, "Solution x"),
        Function[],
        Function[],
        FAST,
        true,  # Singular matrices
        false,
        solve_linear_impl
    ))

    # Matrix exponential tool
    register_tool!(ToolDefinition(
        :matrix_exponential,
        "Compute matrix exponential exp(A)",
        MATRIX,
        [
            ParameterDef(:matrix, Matrix, true, "Square matrix"),
        ],
        ReturnDef(Matrix, "exp(A)"),
        [inputs -> size(inputs[:matrix], 1) == size(inputs[:matrix], 2)],
        Function[],
        FAST,
        false,
        true,
        matrix_exp_impl
    ))

    # Null space tool
    register_tool!(ToolDefinition(
        :nullspace,
        "Compute null space (kernel) of matrix",
        MATRIX,
        [
            ParameterDef(:matrix, Matrix, true, "Matrix"),
        ],
        ReturnDef(Matrix, "Basis for null space"),
        Function[],
        Function[],
        FAST,
        false,
        true,
        nullspace_impl
    ))

    # Determinant tool
    register_tool!(ToolDefinition(
        :determinant,
        "Compute determinant of matrix",
        MATRIX,
        [
            ParameterDef(:matrix, Matrix, true, "Square matrix"),
        ],
        ReturnDef(Number, "Determinant"),
        [inputs -> size(inputs[:matrix], 1) == size(inputs[:matrix], 2)],
        Function[],
        INSTANT,
        false,
        false,
        determinant_impl
    ))

    # Rank tool
    register_tool!(ToolDefinition(
        :matrix_rank,
        "Compute rank of matrix",
        MATRIX,
        [
            ParameterDef(:matrix, Matrix, true, "Matrix"),
        ],
        ReturnDef(Int, "Rank"),
        Function[],
        Function[],
        FAST,
        false,
        false,
        rank_impl
    ))
end

# Implementation functions

function eigenvalues_impl(inputs::Dict{Symbol, Any})
    A = Float64.(inputs[:matrix])
    vals = eigvals(A)
    return (
        eigenvalues = vals,
        real_parts = real.(vals),
        imag_parts = imag.(vals),
        all_real = all(isreal, vals),
        all_negative_real = all(v -> real(v) < 0, vals),
        all_positive_real = all(v -> real(v) > 0, vals)
    )
end

function eigenvectors_impl(inputs::Dict{Symbol, Any})
    A = Float64.(inputs[:matrix])
    normalize = get(inputs, :normalize, true)

    F = eigen(A)
    vals = F.values
    vecs = F.vectors

    if normalize
        for i in axes(vecs, 2)
            vecs[:, i] ./= norm(vecs[:, i])
        end
    end

    return (
        eigenvalues = vals,
        eigenvectors = vecs
    )
end

function decompose_impl(inputs::Dict{Symbol, Any})
    A = Float64.(inputs[:matrix])
    decomp_type = inputs[:type]

    if decomp_type == :lu
        F = lu(A)
        return (type = :lu, L = F.L, U = F.U, p = F.p)

    elseif decomp_type == :qr
        F = qr(A)
        return (type = :qr, Q = Matrix(F.Q), R = F.R)

    elseif decomp_type == :svd
        F = svd(A)
        return (type = :svd, U = F.U, S = F.S, Vt = F.Vt)

    elseif decomp_type == :cholesky
        F = cholesky(A)
        return (type = :cholesky, L = F.L)

    elseif decomp_type == :schur
        F = schur(A)
        return (type = :schur, T = F.T, Z = F.Z)

    else
        error("Unknown decomposition type: $decomp_type")
    end
end

function jacobian_impl(inputs::Dict{Symbol, Any})
    funcs = inputs[:functions]
    vars = inputs[:variables]
    point = get(inputs, :point, nothing)

    n = length(funcs)
    m = length(vars)

    # Numerical Jacobian using finite differences
    if point !== nothing
        h = 1e-8
        J = zeros(n, m)

        for j in 1:m
            point_plus = copy(point)
            point_plus[j] += h

            for i in 1:n
                f_plus = funcs[i](point_plus...)
                f_0 = funcs[i](point...)
                J[i, j] = (f_plus - f_0) / h
            end
        end

        return (jacobian = J, point = point)
    else
        # Symbolic Jacobian (placeholder)
        return (jacobian = zeros(n, m), symbolic = true)
    end
end

function hessian_impl(inputs::Dict{Symbol, Any})
    f = inputs[:function]
    vars = inputs[:variables]
    point = get(inputs, :point, nothing)

    n = length(vars)

    if point !== nothing
        h = 1e-6
        H = zeros(n, n)

        f0 = f(point...)

        for i in 1:n
            for j in 1:n
                point_pp = copy(point)
                point_pm = copy(point)
                point_mp = copy(point)
                point_mm = copy(point)

                point_pp[i] += h; point_pp[j] += h
                point_pm[i] += h; point_pm[j] -= h
                point_mp[i] -= h; point_mp[j] += h
                point_mm[i] -= h; point_mm[j] -= h

                H[i, j] = (f(point_pp...) - f(point_pm...) -
                          f(point_mp...) + f(point_mm...)) / (4 * h^2)
            end
        end

        return (hessian = H, point = point)
    else
        return (hessian = zeros(n, n), symbolic = true)
    end
end

function solve_linear_impl(inputs::Dict{Symbol, Any})
    A = Float64.(inputs[:A])
    b = Float64.(inputs[:b])

    x = A \ b

    # Verify solution
    residual = norm(A * x - b)

    return (
        solution = x,
        residual = residual
    )
end

function matrix_exp_impl(inputs::Dict{Symbol, Any})
    A = Float64.(inputs[:matrix])
    return exp(A)
end

function nullspace_impl(inputs::Dict{Symbol, Any})
    A = Float64.(inputs[:matrix])
    return nullspace(A)
end

function determinant_impl(inputs::Dict{Symbol, Any})
    A = Float64.(inputs[:matrix])
    return det(A)
end

function rank_impl(inputs::Dict{Symbol, Any})
    A = Float64.(inputs[:matrix])
    return rank(A)
end
