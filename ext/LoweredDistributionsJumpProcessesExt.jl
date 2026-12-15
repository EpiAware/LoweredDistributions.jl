module LoweredDistributionsJumpProcessesExt

# JumpProcesses.jl bridge: reads the same full state-space generator
# `ode_problem`/`petri_net` use (`_generator`, core) and turns it into a
# `MassActionJump` over per-state population counts, wrapped as a
# `JumpProblem` ready for exact stochastic simulation (`solve(...,
# SSAStepper())`). Unlike `ode_problem`/`petri_net`, which treat `u` as a
# continuous occupation-probability/concentration vector, a jump process
# needs genuine integer population counts — so the default initial condition
# only fires for a deterministic single-state start (every
# ErlangChain/Coxian/CTMC lowering); a mixture-`α` PhaseType needs an
# explicit `u0`.

import LoweredDistributions: jump_problem
using LoweredDistributions: AbstractLowering, PiecewiseCTMC, _generator, lower
using Distributions: Distribution
using JumpProcesses: ConstantRateJump, DiscreteCallback, DiscreteProblem,
    Direct, JumpProblem, MassActionJump, reset_aggregated_jumps!

function jump_problem(m::AbstractLowering, tspan; u0 = nothing)
    gen = _generator(m)
    Q = gen.Q
    eltype(Q) <: Real || throw(
        ArgumentError(
            "jump_problem needs constant transition rates (a Real element " *
                "type); got $(eltype(Q))."
        )
    )
    n = size(Q, 1)
    u0v = if u0 !== nothing
        u0
    else
        all(x -> isapprox(x, round(x); atol = 1.0e-8), gen.u0) ||
            throw(
            ArgumentError(
                "the lowering has no single deterministic starting state " *
                    "(a mixture initial distribution α); pass an explicit " *
                    "`u0` (a Vector{<:Integer} of per-state population counts)."
            )
        )
        round.(Int, gen.u0)
    end
    rates = eltype(Q)[]
    reactant_stoch = Vector{Pair{Int, Int}}[]
    net_stoch = Vector{Pair{Int, Int}}[]
    for i in 1:n, j in 1:n

        i == j && continue
        Q[i, j] > 0 || continue
        push!(rates, Q[i, j])
        push!(reactant_stoch, [i => 1])
        push!(net_stoch, [i => -1, j => 1])
    end
    isempty(rates) && throw(
        ArgumentError(
            "the lowering has no positive-rate transitions to build a jump " *
                "process from"
        )
    )
    maj = MassActionJump(rates, reactant_stoch, net_stoch; scale_rates = false)
    dprob = DiscreteProblem(u0v, tspan)
    return JumpProblem(dprob, Direct(), maj)
end

# A piecewise chain has rates that change at the breaks. Each transition is a
# constant-rate jump whose rate reads the multiplier in force; a callback sets
# it at each break and resets the aggregated jumps so the next jump is drawn at
# the new rate.
function jump_problem(m::PiecewiseCTMC, tspan; u0 = nothing)
    gen = _generator(m.chain)
    Q = gen.Q
    eltype(Q) <: Real || throw(
        ArgumentError(
            "jump_problem needs constant transition rates (a Real element " *
                "type); got $(eltype(Q))."
        )
    )
    u0v = u0 === nothing ? _default_counts(gen.u0) : u0
    multiplier = Ref(float(first(m.multipliers)))
    function set_multiplier!(t)
        multiplier[] = m.multipliers[searchsortedlast(m.breaks, t) + 1]
        return nothing
    end
    jumps = ConstantRateJump[]
    n = size(Q, 1)
    for i in 1:n, j in 1:n
        i == j && continue
        Q[i, j] > 0 && push!(jumps, _transition_jump(Q[i, j], i, j, multiplier))
    end
    isempty(jumps) && throw(
        ArgumentError(
            "the lowering has no positive-rate transitions to build a jump " *
                "process from"
        )
    )
    switch = DiscreteCallback(
        (u, t, integrator) -> t in m.breaks,
        function (integrator)
            set_multiplier!(integrator.t)
            reset_aggregated_jumps!(integrator)
            return nothing
        end;
        initialize = (c, u, t, integrator) -> set_multiplier!(t),
        save_positions = (false, false)
    )
    set_multiplier!(first(tspan))
    dprob = DiscreteProblem(u0v, tspan)
    return JumpProblem(
        dprob, Direct(), jumps...; tstops = m.breaks, callback = switch
    )
end

# One transition `i -> j` as a constant-rate jump scaled by the multiplier in
# force.
function _transition_jump(rate, i, j, multiplier)
    return ConstantRateJump(
        (u, p, t) -> multiplier[] * rate * u[i],
        integrator -> (integrator.u[i] -= 1; integrator.u[j] += 1; nothing)
    )
end

function _default_counts(u0)
    all(x -> isapprox(x, round(x); atol = 1.0e-8), u0) || throw(
        ArgumentError(
            "the lowering has no single deterministic starting state " *
                "(a mixture initial distribution α); pass an explicit " *
                "`u0` (a Vector{<:Integer} of per-state population counts)."
        )
    )
    return round.(Int, u0)
end

function jump_problem(dist::Distribution, tspan; kwargs...)
    return jump_problem(lower(dist), tspan; kwargs...)
end

end
