module LoweredDistributionsODEAdjointExt

# Reverse-mode derivative of an `ode_problem` solve, so ReverseDiff, Mooncake
# and Enzyme differentiate `solve` without SciMLSensitivity.

using LoweredDistributions: _kolmogorov!, _exp_frechet
using ChainRulesCore: NoTangent
using SciMLBase: SciMLBase, ODEFunction, ODEProblem, FullSpecialize

# `FullSpecialize` keeps `typeof(_kolmogorov!)` visible in the problem type
# (the default `AutoSpecialize` wraps the function), so the adjoint below
# dispatches on a function this package owns.
const _KolmogorovProblem = ODEProblem{
    <:Any, <:Any, true, <:Any,
    <:ODEFunction{true, FullSpecialize, typeof(_kolmogorov!)},
}

# The solution at time t is `exp(Qt' t) u0`, so a solve has a closed-form
# adjoint: for the cotangent `Δ_k` of the state saved at `t_k`,
# `ū0 = Σ exp(Qt' t_k)' Δ_k` and `Q̄t = Σ t_k L(t_k Qt', Δ_k u0')`, with `L`
# the Frechet derivative of the matrix exponential. This is the adjoint that
# SciMLSensitivity would otherwise be needed for.
function SciMLBase._concrete_solve_adjoint(
        prob::_KolmogorovProblem, alg, sensealg, u0, p, originator, args...;
        kwargs...
    )
    sol = SciMLBase.solve(SciMLBase.remake(prob; u0 = u0, p = p), alg, args...; kwargs...)
    ts = sol.t
    function pullback(Δ)
        Δu = _state_cotangents(Δ, length(ts))
        ū0 = zero(u0)
        Q̄ = zero(p)
        for k in eachindex(ts)
            A = p .* ts[k]
            ū0 .+= exp(A') * Δu[k]
            Q̄ .+= ts[k] .* _exp_frechet(A', Δu[k] * u0')
        end
        return _adjoint_layout(originator, ū0, Q̄)
    end
    return sol, pullback
end

function _state_cotangents(Δ::AbstractArray{<:Number}, n)
    M = reshape(Δ, :, n)
    return [M[:, k] for k in 1:n]
end
_state_cotangents(Δ::AbstractVector{<:AbstractVector}, n) = Δ
_state_cotangents(Δ, n) = _state_cotangents(getproperty(Δ, :u), n)

# ReverseDiff and Tracker drop the leading function slot; every other
# originator (ChainRules, Mooncake, Enzyme) returns the full `solve_up` layout.
function _adjoint_layout(::Any, ū0, Q̄)
    return (NoTangent(), NoTangent(), NoTangent(), ū0, Q̄, NoTangent())
end
function _adjoint_layout(
        ::Union{SciMLBase.ReverseDiffOriginator, SciMLBase.TrackerOriginator},
        ū0, Q̄
    )
    return (NoTangent(), NoTangent(), ū0, Q̄, NoTangent())
end

end
