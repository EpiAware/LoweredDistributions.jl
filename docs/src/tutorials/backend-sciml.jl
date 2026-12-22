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
