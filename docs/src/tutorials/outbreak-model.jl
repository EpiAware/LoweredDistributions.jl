md"""
# [An outbreak model from a tree of delays](@id outbreak-model)

The stages of a compartmental model can come from the delays of a case.
Here a case is infected, becomes ill, and then either recovers or dies.
Each delay is lowered to stages, and the stages go into an SEIR-type outbreak.
"""

using LoweredDistributions
using LoweredDistributions: initial_distribution, state_index, subgenerator
using ComposedDistributions, ModifiedDistributions, Distributions
using LinearAlgebra
using OrdinaryDiffEqTsit5
using CairoMakie, AlgebraOfGraphics, DataFramesMeta

CairoMakie.activate!(type = "png", px_per_unit = 2)
set_theme!(theme_latexfonts(); fontsize = 14)

# ## The delays of a case
#
# Recovery and death race each other.
# A treatment halves the hazard of death, which `modify` does on the log scale.

incubation = Gamma(2.0, 1.5)
illness = compete(
    :recover => Gamma(3.0, 2.0),
    :die => modify(Exponential(20.0), log(0.5))
)
case = sequential(:infect_onset => incubation, :onset_outcome => illness)

# The race gives the risk of death.

probs(illness)

# ## The stages
#
# The incubation period lowers to a chain of stages.
# Lowering the race to a [`CTMC`](@ref) keeps one final state for each outcome.

latent = lower(incubation)
ill = lower(illness, CTMC)
ill.states

# ## The outbreak
#
# New infections enter the latent stages, people who leave those become ill, and everyone who is ill and has no outcome is infectious.
# Each group of stages moves by the transpose of its generator.

function outbreak!(du, u, p, t)
    exposed, sick = p.exposed, p.sick
    leaving_latent = -dot(sum(p.S; dims = 2), u[exposed])
    new_infections = p.β * u[1] * sum(u[sick][p.infectious])
    du[1] = -new_infections
    du[exposed] = p.S' * u[exposed] + new_infections * p.α
    du[sick] = p.Q' * u[sick] + leaving_latent * p.start
    return nothing
end

α, S = initial_distribution(latent), subgenerator(latent)
n_latent, n_ill = length(α), length(ill.states)
outcomes = [state_index(ill, :recover), state_index(ill, :die)]
R0 = 2.5
p = (
    β = R0 / mean(illness), α = α, S = S, Q = ill.Q, start = ill.init,
    exposed = 1 .+ (1:n_latent), sick = 1 + n_latent .+ (1:n_ill),
    infectious = setdiff(1:n_ill, outcomes),
)

# One person in a thousand has just been infected.

u0 = [0.999; 0.001 * α; zeros(n_ill)]
sol = solve(ODEProblem(outbreak!, u0, (0.0, 120.0), p), Tsit5());

#-

groups = [
    "Latent" => p.exposed, "Ill" => p.sick[p.infectious],
    "Died" => p.sick[outcomes[2:2]],
]
days = 0.0:0.5:120.0
epidemic = vcat(
    (
        DataFrame(
            day = days, share = [sum(sol(t)[stages]) for t in days], group = name
        ) for (name, stages) in groups
    )...
)
draw(
    data(epidemic) * mapping(:day, :share, color = :group => "") *
        visual(Lines, linewidth = 2);
    axis = (xlabel = "Day", ylabel = "Share of the population")
)

# ## The same delays, for a fit
#
# `case` is also a distribution, so the delays that drive the outbreak can be fitted to case records.
# This is the log density of a case who became ill after 2 days and died 9 days later.

logpdf(case, (infect_onset = 2.0, onset_outcome = (recover = missing, die = 9.0)))
