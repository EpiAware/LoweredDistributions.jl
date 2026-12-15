# Matrix exponentials for the lowering, with no Lowered-specific types so the
# file can move to a shared package.
#
# `_matrix_exp(A)` is `exp(A)` by scaling and squaring with a Taylor inner
# series, written with plain `*` and `+` so it runs on ForwardDiff duals and
# ReverseDiff tracked values, which `LinearAlgebra.exp` cannot.
# `_matrix_expm1(A)` is `exp(A) - I` without the cancellation of subtracting
# the identity, and `_matrix_exp_scaled(A)` is `exp(A)` as `(E, logscale)` so a
# large time does not underflow.
#
# The derivative rules for these functions live in the ChainRulesCore,
# Enzyme, Mooncake and ReverseDiff extensions. They share `_exp_frechet`, the
# Frechet derivative of the exponential through one block-matrix exponential.

# `LinearAlgebra.exp` is not used because it has no method for ForwardDiff Duals
# or ReverseDiff tracked values, which `lower` is differentiated through.
# The series stops when every entry of the next term is below machine precision
# relative to that entry of the sum, not on an absolute tolerance: a small entry
# of `exp(A)`, such as the density of a multi-phase law at a short time, needs
# its higher-order terms to keep its relative precision.
function _converged(term, E)
    return all(i -> abs(term[i]) <= eps(Float64) * abs(E[i]), eachindex(E))
end

# Matrix exponential via scaling-and-squaring with a Taylor inner series, using
# LinearAlgebra's `*` (BLAS gemm for `Matrix{Float64}`) — proven to
# differentiate correctly at all sizes under Mooncake and Enzyme, so this is
# not rewritten as a BLAS-free loop. The squaring count `s` and the
# convergence break are plain scalar control flow: comparisons and
# `ceil(Int, ...)` on a Dual/TrackedReal already collapse to plain numbers
# under ForwardDiff / ReverseDiff, and Enzyme / Mooncake run the primal pass
# on plain `Float64` regardless, so no extra AD-stripping is needed here.
function _matrix_exp(A::AbstractMatrix)
    n = size(A, 1)
    T = promote_type(eltype(A), Float64)
    nrm = maximum(sum(abs, A; dims = 2))
    s = max(0, ceil(Int, log2(nrm + eps())))
    B = A ./ (2^s)
    E = Matrix{T}(I, n, n)
    term = Matrix{T}(I, n, n)
    for k in 1:30
        term = (term * B) ./ k
        E = E .+ term
        _converged(term, E) && break
    end
    for _ in 1:s
        E = E * E
    end
    return E
end


# `exp(A) - I` without the cancellation of subtracting the identity: the Taylor
# series starts at the linear term, and each squaring uses
# `expm1(2B) = 2 expm1(B) + expm1(B)^2`. This keeps the left tail of a
# phase-type cdf accurate, where `1 - ccdf` would lose every digit.
function _matrix_expm1(A::AbstractMatrix)
    n = size(A, 1)
    T = promote_type(eltype(A), Float64)
    nrm = maximum(sum(abs, A; dims = 2))
    s = max(0, ceil(Int, log2(nrm + eps())))
    B = A ./ (2^s)
    term = Matrix{T}(I, n, n)
    M = zeros(T, n, n)
    for k in 1:30
        term = (term * B) ./ k
        M = M .+ term
        maximum(abs, term) < 1.0e-17 && break
    end
    for _ in 1:s
        M = 2 .* M .+ M * M
    end
    return M
end

# `exp(A)` as `(E, logscale)` (the small-norm exponential goes through
# `_matrix_exp`, so it shares that function's derivative rules) with
# `exp(A) = E * exp(logscale)` and `maximum(abs, E) = 1`, rescaling after each
# squaring so a large time does not underflow before its logarithm is taken.
function _matrix_exp_scaled(A::AbstractMatrix)
    T = promote_type(eltype(A), Float64)
    nrm = maximum(sum(abs, A; dims = 2))
    s = max(0, ceil(Int, log2(nrm + eps())))
    E = _matrix_exp(A ./ (2^s))
    logscale = zero(T)
    for _ in 1:s
        E = E * E
        logscale = 2 * logscale
        c = maximum(abs, E)
        E = E ./ c
        logscale = logscale + log(c)
    end
    return E, logscale
end

# The Frechet derivative of `exp` at `A` in direction `E`: the upper-right block
# of `exp([A E; 0 A])`. With `A'` and a cotangent `G` it is the adjoint, so one
# routine gives the forward and the reverse rule.
function _exp_frechet(A::AbstractMatrix, E::AbstractMatrix)
    n = size(A, 1)
    T = promote_type(eltype(A), eltype(E), Float64)
    M = T[
        if i <= n && j <= n
            A[i, j]
        elseif i <= n
            E[i, j - n]
        elseif j > n
            A[i - n, j - n]
        else
            zero(T)
        end
            for i in 1:(2n), j in 1:(2n)
    ]
    return _matrix_exp(M)[1:n, (n + 1):(2n)]
end
