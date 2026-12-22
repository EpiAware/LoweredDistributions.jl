module LoweredDistributionsReverseDiffExt

import LoweredDistributions: _dense, _quantile_root
using Distributions: Distributions
using EpiAwareADTools: primal, primal_distribution
using ReverseDiff: ReverseDiff, SpecialInstruction, TrackedReal

# `hcat` and `vcat` of tracked scalars record one tape node, which an
# `Array{<:TrackedReal}` of mixed origin types cannot do under broadcasting.
_dense(A::ReverseDiff.TrackedArray{<:Any, <:Any, 1}) = A
_dense(A::ReverseDiff.TrackedArray{<:Any, <:Any, 2}) = A
_dense(v::AbstractVector{<:ReverseDiff.TrackedReal}) = vcat(v...)
function _dense(A::AbstractMatrix{<:ReverseDiff.TrackedReal})
    return reduce(hcat, (vcat(c...) for c in eachcol(A)))
end

# A compiled tape is replayed at new parameter values, so the search for the
# root is an instruction that runs again, not a constant. It passes nothing
# back: the Newton step after it carries the derivative.
function _quantile_root(::Type{<:TrackedReal}, d, u::Real, start::Real)
    tape = ReverseDiff.tape(Distributions.params(d)..., u)
    tape === ReverseDiff.NULL_TAPE && return _plain_root(d, u)
    root = ReverseDiff.track(_plain_root(d, u), tape)
    ReverseDiff.record!(tape, SpecialInstruction, _quantile_root, (d, u), root)
    return root
end

function _plain_root(d, u)
    _pull(Distributions.params(d))
    _pull(u)
    plain = primal_distribution(d)
    return _quantile_root(Float64, plain, primal(u), 1.0)
end

# Bring values read out of a tracked array up to date with it.
_pull(x::TrackedReal) = ReverseDiff.pull_value!(x)
_pull(x::AbstractArray{<:TrackedReal}) = foreach(_pull, x)
_pull(x::ReverseDiff.TrackedArray) = nothing
_pull(x::Tuple) = foreach(_pull, x)
_pull(x) = nothing

@noinline function ReverseDiff.special_forward_exec!(
        instruction::SpecialInstruction{typeof(_quantile_root)}
    )
    ReverseDiff.value!(instruction.output, _plain_root(instruction.input...))
    return nothing
end

@noinline function ReverseDiff.special_reverse_exec!(
        instruction::SpecialInstruction{typeof(_quantile_root)}
    )
    ReverseDiff.unseed!(instruction.output)
    return nothing
end

end # module
