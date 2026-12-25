md"""
# [SciMLBase: the ODE view](@id backend-sciml)

`ode_problem` builds the ODE for the share of people in each compartment.
The last entry is the share who have finished the delay.
"""

using LoweredDistributions
using LoweredDistributions: ode_problem
using Distributions
using SciMLBase
using OrdinaryDiffEqTsit5
using CairoMakie
using AlgebraOfGraphics
using DataFramesMeta

CairoMakie.activate!(type = "png", px_per_unit = 2)
set_theme!(theme_latexfonts(); fontsize = 14)
delay = Gamma(3.0, 1.5)
sol = solve(ode_problem(lower(delay), (0.0, 15.0)), Tsit5());

# People move through the three compartments in turn, and the finished share rises to one.
# That rising curve is the cdf of the delay.

ts = collect(0.0:0.1:15.0)
labels = ["compartment 1", "compartment 2", "compartment 3", "finished"]
shares = reduce(
    vcat,
    DataFrame(t = ts, share = [sol(t)[i] for t in ts], state = label)
        for (i, label) in enumerate(labels)
)
draw(
    data(shares) *
        mapping(:t, :share, color = :state) *
        visual(Lines, linewidth = 2);
    axis = (xlabel = "Time (days)", ylabel = "Share of people")
)

# ## A branching process
#
# `lower` takes a `branching` process from ComposedDistributions too.
# Here each infected person has two contacts on average, and each contact is infected after a Gamma delay unless isolation comes first.
# The ODE gives the expected number infected so far, close to the mean of 500 simulated outbreaks.

using ComposedDistributions
using LoweredDistributions: state_index
using Random, Statistics

outbreak = branching(
    Poisson(2.0),
    compete(:birth => Gamma(2.0, 2.0), :isolated => Exponential(10.0))
)
model = lower(outbreak)
expected = solve(ode_problem(model, (0.0, 20.0)), Tsit5())
infected(t) = expected(t)[state_index(model, :birth)]

rng = MersenneTwister(1)
days = 0:20
counts = map(1:500) do _
    births = rand(rng, outbreak; max_time = 20.0).individuals
    [count(p -> 0 < p.birth_time <= t, births) for t in days]
end
curves = DataFrame(
    t = repeat(days, 2),
    n = [infected.(days); mean(counts)],
    source = repeat(["ODE", "mean of 500 outbreaks"]; inner = length(days))
)
draw(
    data(curves) *
        mapping(:t, :n, color = :source, linestyle = :source) *
        visual(Lines, linewidth = 2);
    axis = (xlabel = "Time (days)", ylabel = "People infected so far")
)
