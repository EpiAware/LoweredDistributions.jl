# Series composition (convolution) of phase-types. A sum of independent delays
# is itself phase-type: run the first phase-type to absorption, then enter the
# next by its own initial distribution. Shared machinery behind the
# ConvolvedDistributions lowering bridge (and, later, the Sequential composer
# bridge) — both fold a sequence of component phase-types into one.

@doc raw"""
    _convolve_phase_types(pts)

Fold an iterable of [`PhaseType`](@ref)s into the single `PhaseType` of their
convolution — the delay of passing through each in turn. Exact rather than
fitted: the convolution of phase-types is a phase-type, carrying
`sum(length(p.α) for p in pts)` phases.
"""
_convolve_phase_types(pts) = reduce(_convolve_two, pts)

# Pairwise series composition of `p` then `q`. With `p`'s exit-rate vector
# `s = -S_p 1` (each phase's rate to absorption), the composite generator is
# block-upper-triangular — `p`'s phases, then `q`'s, with `s α_q'` routing `p`'s
# absorption into `q`'s initial distribution:
#
#     S = [ S_p   s α_q' ]     α = [ α_p ; 0 ]
#         [ 0     S_q    ]
#
# `p`'s phases now leak into `q` rather than to absorption, so every row sum
# stays ≤ 0 and the block is a valid sub-generator. All blocks are promoted to a
# common element type, so a differentiated component rate carries straight
# through (no concrete-Float64 field truncates an AD dual).
function _convolve_two(p::PhaseType, q::PhaseType)
    return PhaseType(_in_series(p.α, p.S, _exits(p.S), q.α, q.S)...)
end

# The starts and rates of phases `(α, S)`, left at the rates `ends` for the
# phases `(β, R)`.
function _in_series(α, S, ends, β, R)
    T = promote_type(eltype(α), eltype(S), eltype(β), eltype(R))
    m, k = length(α), length(α) + length(β)
    joined = T[
        if i <= m
            j <= m ? S[i, j] : ends[i] * β[j - m]
        else
            j <= m ? zero(T) : R[i - m, j - m]
        end
            for i in 1:k, j in 1:k
    ]
    return _padded(α, length(β)), joined
end
