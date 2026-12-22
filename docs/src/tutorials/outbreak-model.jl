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
untreated = compete(:recover => Gamma(3.0, 2.0), :die => Exponential(20.0))
treated = compete(
    :recover => Gamma(3.0, 2.0),
    :die => modify(Exponential(20.0), log(0.5))
)

# The race gives the risk of death.

probs(untreated).die, probs(treated).die

# ## The stages
#
# The incubation period lowers to a chain of stages.
# Lowering the race to a [`CTMC`](@ref) keeps one final state for each outcome.

latent = lower(incubation)
lower(treated, CTMC).states

# ## The outbreak
#
# New infections enter the latent stages, and people who leave those become ill.
# Everyone who is ill and has no outcome is infectious.
# Each group of stages moves by the transpose of its generator.

function outbreak(illness; β = 0.45, days = 0.0:0.5:100.0)
    α, S = initial_distribution(latent), subgenerator(latent)
    ill = lower(illness, CTMC)
    exposed = 1 .+ eachindex(α)
    sick = last(exposed) .+ eachindex(ill.states)
    recovered = sick[state_index(ill, :recover)]
    died = sick[state_index(ill, :die)]
    infectious = setdiff(sick, (recovered, died))

    function step!(du, u, p, t)
        new_infections = β * u[1] * sum(u[infectious])
        leaving_latent = -dot(sum(S; dims = 2), u[exposed])
        du[1] = -new_infections
        du[exposed] = S' * u[exposed] + new_infections * α
        du[sick] = ill.Q' * u[sick] + leaving_latent * ill.init
        return nothing
    end
    ## One person in a thousand has just been infected.
    start = [0.999; 0.001 * α; zero(ill.init)]
    sol = solve(ODEProblem(step!, start, (first(days), last(days))), Tsit5())
    share(stages) = [sum(sol(t)[stages]) for t in days]
    return DataFrame(
        day = days, Latent = share(exposed), Ill = share(infectious),
        Died = share([died])
    )
end

function plot_shares(shares)
    return draw(
        data(shares) * mapping(:day, :share, color = :group => "") *
            visual(Lines, linewidth = 2);
        axis = (xlabel = "Day", ylabel = "Share of the population")
    )
end

with_treatment = outbreak(treated)
plot_shares(
    stack(
        with_treatment, [:Latent, :Ill, :Died];
        variable_name = :group, value_name = :share
    )
)

# ## The effect of treatment
#
# Changing one delay in the race changes the deaths.

deaths = vcat(
    DataFrame(
        day = with_treatment.day, share = with_treatment.Died,
        group = "Treated"
    ),
    DataFrame(
        day = with_treatment.day, share = outbreak(untreated).Died,
        group = "Untreated"
    )
)
plot_shares(deaths)

# ## The same delays, for a fit
#
# The tree of a case is also a distribution, so the delays that drive the outbreak can be fitted to case records.
# This is the log density of a case who became ill after 2 days and died 9 days later.

case = sequential(:infect_onset => incubation, :onset_outcome => treated)
logpdf(case, (infect_onset = 2.0, onset_outcome = (recover = missing, die = 9.0)))
