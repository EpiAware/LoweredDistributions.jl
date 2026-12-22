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
using JumpProcesses: ConstantRateJump, DiscreteCallback, DiscreteProblem,
    Direct, JumpProblem, MassActionJump, reset_aggregated_jumps!

function jump_problem(m::AbstractLowering, tspan; u0 = nothing)
    gen = _generator(m)
    moves = _transitions(gen.Q)
    maj = MassActionJump(
        [rate for (_, _, rate) in moves],
        [[i => 1] for (i, _, _) in moves],
        [[i => -1, j => 1] for (i, j, _) in moves]; scale_rates = false
    )
    u0v = u0 === nothing ? _default_counts(gen.u0) : u0
    return JumpProblem(DiscreteProblem(u0v, tspan), Direct(), maj)
end

# Every transition `i -> j` with a positive rate, as `(i, j, rate)`.
function _transitions(Q)
    eltype(Q) <: Real || throw(
        ArgumentError(
            "jump_problem needs constant transition rates (a Real element " *
                "type); got $(eltype(Q))."
        )
    )
    states = axes(Q, 1)
    moves = [
        (i, j, Q[i, j]) for i in states for j in states if i != j && Q[i, j] > 0
    ]
    isempty(moves) && throw(
        ArgumentError(
            "the lowering has no positive-rate transitions to build a jump " *
                "process from"
        )
    )
    return moves
end

# A piecewise chain has rates that change at the breaks. Each transition is a
# constant-rate jump whose rate reads the multiplier in force; a callback sets
# it at each break and resets the aggregated jumps so the next jump is drawn at
# the new rate.
function jump_problem(m::PiecewiseCTMC, tspan; u0 = nothing)
    gen = _generator(m.chain)
    u0v = u0 === nothing ? _default_counts(gen.u0) : u0
    multiplier = Ref(float(first(m.multipliers)))
    function set_multiplier!(t)
        multiplier[] = m.multipliers[searchsortedlast(m.breaks, t) + 1]
        return nothing
    end
    jumps = [
        _transition_jump(rate, i, j, multiplier)
            for (i, j, rate) in _transitions(gen.Q)
    ]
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

function jump_problem(dist, tspan; kwargs...)
    return jump_problem(lower(dist), tspan; kwargs...)
end

end
