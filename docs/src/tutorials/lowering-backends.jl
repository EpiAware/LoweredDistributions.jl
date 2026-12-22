md"""
# [Lowering a distribution to a dynamical system](@id lowering-backends)

A delay distribution and a compartmental model can describe the same thing.
`Gamma(3, 1.5)` is a waiting time, and it is also three compartments in series, each left at rate `1/1.5`.
`lower` turns the first into the second.
"""

using LoweredDistributions
using LoweredDistributions: lowering_to_distribution
using Distributions
using CairoMakie
using AlgebraOfGraphics
using DataFramesMeta

CairoMakie.activate!(type = "png", px_per_unit = 2)
set_theme!(theme_latexfonts(); fontsize = 14)
lower(Gamma(3.0, 1.5))

md"""
## A delay with no exact compartments

Most delays have no exact set of compartments.
`lower` then finds one with the same mean, and a variance as close as a whole number of compartments allows.
Here a `LogNormal` delay becomes four compartments in series.
"""

delay = LogNormal(1.0, 0.5)
chain = lower(delay)

# `lowering_to_distribution` gives the delay that the compartments produce, so the two can be compared before you use them.

ts = collect(0.0:0.05:12.0)
curves = vcat(
    DataFrame(t = ts, density = pdf.(delay, ts), delay = "LogNormal"),
    DataFrame(
        t = ts, density = pdf.(lowering_to_distribution(chain), ts),
        delay = "Compartments"
    )
)
draw(
    data(curves) *
        mapping(:t, :density, color = :delay) *
        visual(Lines, linewidth = 2);
    axis = (xlabel = "Delay (days)", ylabel = "Density")
)

md"""
A delay more variable than an exponential gets two compartments side by side instead of in series.
[The forms a lowering can take](@ref lowering-forms) shows each case.

## Which backend do I want?

| Backend | Entry point | Use it to |
|:--|:--|:--|
| [SciMLBase](@ref backend-sciml) | `ode_problem` | solve for the share of people in each compartment over time |
| [Catalyst](@ref backend-catalyst) | `linear_chain_reactions` | put a delay inside a larger model |
| [JumpProcesses](@ref backend-jump) | `jump_problem` | simulate individuals moving through the compartments |
| [AlgebraicPetri](@ref backend-petri) | `petri_net` | build a Petri net for the AlgebraicJulia packages |

## Where next

- [Composing delays](@ref composing-delays) lowers several delays at once.
- [Public API](@ref public-api) has the full interface, including `ctmc` for building a chain by hand.
"""
