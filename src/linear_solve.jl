# A linear solve that every AD backend differentiates.
#
# `\` on a dense matrix goes through LAPACK, and through `LinearAlgebra`
# internals that Enzyme forward cannot type, and it has no method for the
# `Matrix{TrackedReal}` a ReverseDiff trace of a lowering produces.
# The matrices solved here are `-S` for a sub-generator `S`, or `-S - z I`: a
# nonsingular M-matrix, or a row diagonally dominant matrix for an imaginary
# shift. Gaussian elimination without pivoting is stable for both, and it is
# plain scalar arithmetic that each backend traces.

# Solve `N x = b` and report whether every pivot was positive, which for the
# `-S - t I` of a real shift `t` means `N` is a nonsingular M-matrix.
function _solve_pivots(N::AbstractMatrix, b::AbstractVector)
    n = length(b)
    T = promote_type(eltype(N), eltype(b))
    A = Matrix{T}(N)
    x = Vector{T}(b)
    positive = true
    for k in 1:n
        pivot = A[k, k]
        positive &= real(pivot) > 0
        for i in (k + 1):n
            f = A[i, k] / pivot
            for j in (k + 1):n
                A[i, j] -= f * A[k, j]
            end
            x[i] -= f * x[k]
        end
    end
    for i in n:-1:1
        s = x[i]
        for j in (i + 1):n
            s -= A[i, j] * x[j]
        end
        x[i] = s / A[i, i]
    end
    return x, positive
end

_solve(N::AbstractMatrix, b::AbstractVector) = first(_solve_pivots(N, b))

# The ReverseDiff extension turns an array of tracked scalars, which a lowering
# built element by element produces, into one tracked array, so that array
# operations record on the tape. Every other array is returned as it is.
_dense(A::AbstractArray) = A
