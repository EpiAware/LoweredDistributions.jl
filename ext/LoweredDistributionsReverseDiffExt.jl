module LoweredDistributionsReverseDiffExt

import LoweredDistributions: _chosen_again, _dense, _held_choice, _quantile_root
using LoweredDistributions: _fit_stages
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

# A call that is made again on each replay, with its derivative.
struct _Again{F}
    f::F
end

function _chosen_again(::Type{<:TrackedReal}, f::F, args::Vararg{Any, N}) where
    {F, N}
    tape = ReverseDiff.tape(args...)
    value = f(map(_current, args)...)
    tape === ReverseDiff.NULL_TAPE && return value
    output = ReverseDiff.track(value, tape)
    ReverseDiff.record!(tape, SpecialInstruction, _Again(f), args, output)
    return output
end

_current(x) = (_pull(x); primal(x))

@noinline function ReverseDiff.special_forward_exec!(
        instruction::SpecialInstruction{<:_Again}
    )
    values = map(_current, instruction.input)
    ReverseDiff.value!(instruction.output, instruction.func.f(values...))
    return nothing
end

# The derivative is that of a new tape, which makes the choices the values call
# for. Numbers are held in vectors, as a tape takes only arrays.
@noinline function ReverseDiff.special_reverse_exec!(
        instruction::SpecialInstruction{<:_Again}
    )
    values = map(_current, instruction.input)
    arrays = map(x -> x isa Real ? [x] : x, values)
    call(xs...) = instruction.func.f(
        map((x, v) -> v isa Real ? x[1] : x, xs, values)...
    )
    slopes = ReverseDiff.gradient(call, arrays)
    seed = ReverseDiff.deriv(instruction.output)
    foreach(instruction.input, slopes) do x, slope
        x isa Real ? ReverseDiff._add_to_deriv!(x, seed * only(slope)) :
            ReverseDiff._add_to_deriv!(x, seed .* slope)
    end
    ReverseDiff.unseed!(instruction.output)
    return nothing
end

# A check that a replay needs the fit the tape was recorded with, which holds
# as many stages as it had then. It passes nothing back.
struct _SameFit
    stages::Int
end

function _held_choice(scv::TrackedReal)
    tape = ReverseDiff.tape(scv)
    tape === ReverseDiff.NULL_TAPE && return scv
    ReverseDiff.record!(
        tape, SpecialInstruction, _SameFit(_fit_stages(primal(scv))), (scv,),
        nothing
    )
    return scv
end

@noinline function ReverseDiff.special_forward_exec!(
        instruction::SpecialInstruction{_SameFit}
    )
    now = _fit_stages(_current(only(instruction.input)))
    recorded = instruction.func.stages
    now == recorded || throw(
        ArgumentError(
            "a compiled ReverseDiff tape keeps the stages `lower` chose when " *
                "it was recorded, $(_described(recorded)), and this delay " *
                "needs $(_described(now)). Fix the number with " *
                "`lower(dist, PhaseType; phases = k)`, or use " *
                "`AutoReverseDiff(compile = false)`"
        )
    )
    return nothing
end
_described(stages) = stages == 0 ? "two side by side" : "$stages in a row"

@noinline ReverseDiff.special_reverse_exec!(
    ::SpecialInstruction{_SameFit}
) = nothing

end # module
