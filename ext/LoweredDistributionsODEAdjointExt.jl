module LoweredDistributionsODEAdjointExt

# Reverse-mode derivative of an `ode_problem` solve, so ReverseDiff, Mooncake
# and Enzyme differentiate `solve` without SciMLSensitivity.

using EpiAwareADTools: matrix_exp, matrix_exp_frechet
using LoweredDistributions: _kolmogorov!, _PiecewiseKolmogorov
using ChainRulesCore: NoTangent
using SciMLBase: SciMLBase, ODEFunction, ODEProblem, FullSpecialize

# `FullSpecialize` keeps `typeof(_kolmogorov!)` visible in the problem type
# (the default `AutoSpecialize` wraps the function), so the adjoint below
# dispatches on a function this package owns.
# The ordinary forward solve, with the effective `u0` and `p` of the call.
function _primal_solve(prob, u0, p, alg, args...; kwargs...)
    return SciMLBase.solve(
        SciMLBase.remake(prob; u0 = u0, p = p), alg, args...; kwargs...
    )
end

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
    sol = _primal_solve(prob, u0, p, alg, args...; kwargs...)
    ts = sol.t
    function pullback(Δ)
        Δu = _state_cotangents(Δ, length(ts))
        ū0 = zero(u0)
        Q̄ = zero(p)
        for k in eachindex(ts)
            A = p .* ts[k]
            ū0 .+= exp(A') * Δu[k]
            Q̄ .+= ts[k] .* matrix_exp_frechet(A', Δu[k] * u0')
        end
        return _adjoint_layout(originator, ū0, Q̄)
    end
    return sol, pullback
end

const _PiecewiseProblem = ODEProblem{
    <:Any, <:Any, true, <:Any,
    <:ODEFunction{true, FullSpecialize, <:_PiecewiseKolmogorov},
}

# A piecewise chain is a product of matrix exponentials, one per interval, so
# its solve has a closed-form adjoint too. A backward sweep over the intervals
# carries the cotangent of the state at each interval's start: an interval
# adds the cotangents of the saved points inside it and passes the rest on
# through its own exponential. The parameters are `[vec(Q'); multipliers]`.
function SciMLBase._concrete_solve_adjoint(
        prob::_PiecewiseProblem, alg, sensealg, u0, p, originator, args...;
        kwargs...
    )
    sol = _primal_solve(prob, u0, p, alg, args...; kwargs...)
    ts = sol.t
    f = prob.f.f
    n = f.n
    breaks = f.breaks
    function pullback(Δ)
        Δu = _state_cotangents(Δ, length(ts))
        Qt = reshape(p[1:(n * n)], n, n)
        c = p[(n * n + 1):end]
        first_interval = searchsortedlast(breaks, first(ts)) + 1
        last_interval = searchsortedlast(breaks, last(ts)) + 1
        lo(j) = j == first_interval ? first(ts) : breaks[j - 1]
        hi(j) = j == last_interval ? last(ts) : breaks[j]
        v = Vector{typeof(u0)}(undef, last_interval)
        v[first_interval] = u0
        for j in first_interval:(last_interval - 1)
            v[j + 1] = matrix_exp(c[j] .* Qt .* (hi(j) - lo(j))) * v[j]
        end
        λ = zero(u0)
        Q̄ = zero(Qt)
        c̄ = zero(c)
        for j in last_interval:-1:first_interval
            A = c[j] .* Qt
            Ā = zero(Qt)
            λv = zero(u0)
            if j < last_interval
                ℓ = hi(j) - lo(j)
                λv += matrix_exp((A .* ℓ)') * λ
                Ā += ℓ .* matrix_exp_frechet((A .* ℓ)', λ * v[j]')
            end
            for i in eachindex(ts)
                searchsortedlast(breaks, ts[i]) + 1 == j || continue
                τ = ts[i] - lo(j)
                λv += matrix_exp((A .* τ)') * Δu[i]
                Ā += τ .* matrix_exp_frechet((A .* τ)', Δu[i] * v[j]')
            end
            Q̄ += c[j] .* Ā
            c̄[j] = sum(Ā .* Qt)
            λ = λv
        end
        return _adjoint_layout(originator, λ, vcat(vec(Q̄), c̄))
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
