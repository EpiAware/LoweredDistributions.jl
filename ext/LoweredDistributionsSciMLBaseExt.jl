module LoweredDistributionsSciMLBaseExt

# SciMLBase.jl bridge: `_generator` (core) reads any AbstractLowering's full
# state-space generator; this extension wraps `du/dt = Q' u` as an
# `ODEProblem`. `Q'` is passed as the problem's `p` (SciMLBase parameter
# slot), not closed over, and `u0` is promoted to match its element type
# BEFORE the problem is built — the standard pattern for a Dual/tracked
# parameter (e.g. a distribution rate under AD) to propagate through the
# solver's own state buffers rather than silently truncating back to Float64.

import LoweredDistributions: ode_problem
using LoweredDistributions: AbstractLowering, _generator, lower
using LoweredDistributions: _kolmogorov!, PiecewiseCTMC, _PiecewiseKolmogorov,
    _piecewise_parameters
using SciMLBase: ODEFunction, ODEProblem, FullSpecialize, DiscreteCallback

function ode_problem(m::AbstractLowering, tspan; u0 = nothing)
    gen = _generator(m)
    Qt = permutedims(gen.Q)
    u0v = u0 === nothing ? gen.u0 : u0
    T = promote_type(eltype(Qt), eltype(u0v))
    u0v = T[T(x) for x in u0v]
    f = ODEFunction{true, FullSpecialize}(_kolmogorov!)
    return ODEProblem(f, u0v, tspan, Qt)
end

# Any delay, through the chain it lowers to.
ode_problem(d, tspan; kwargs...) = ode_problem(lower(d), tspan; kwargs...)

# A piecewise chain solves `du/dt = c(t) Q' u`, with the break times as stop
# points so a fixed-step or adaptive solver lands on each switch.
function ode_problem(m::PiecewiseCTMC, tspan; u0 = nothing)
    gen = _generator(m.chain)
    p = _piecewise_parameters(m)
    u0v = u0 === nothing ? gen.u0 : u0
    T = promote_type(eltype(p), eltype(u0v))
    u0v = T[T(x) for x in u0v]
    rhs = _PiecewiseKolmogorov(length(u0v), m.breaks, Ref(1))
    function set_segment!(t)
        rhs.segment[] = searchsortedlast(rhs.breaks, t) + 1
        return nothing
    end
    switch = DiscreteCallback(
        (u, t, integrator) -> t in rhs.breaks,
        integrator -> set_segment!(integrator.t);
        initialize = (c, u, t, integrator) -> set_segment!(t),
        save_positions = (false, false)
    )
    f = ODEFunction{true, FullSpecialize}(rhs)
    return ODEProblem(f, u0v, tspan, p; tstops = m.breaks, callback = switch)
end
end
