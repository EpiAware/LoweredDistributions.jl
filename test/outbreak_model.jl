# A tree of delays, lowered to stages, run as an outbreak and as one cohort.

@testitem "a composed tree drives an ODE outbreak" begin
    using LoweredDistributions, ComposedDistributions, ModifiedDistributions
    using LoweredDistributions: initial_distribution, state_index, subgenerator
    using Distributions, LinearAlgebra, OrdinaryDiffEqTsit5, Test

    incubation = Gamma(2.0, 1.5)
    illness = compete(
        :recover => Gamma(3.0, 2.0),
        :die => modify(Exponential(20.0), log(0.5))
    )
    latent, ill = lower(incubation), lower(illness, CTMC)
    α, S = initial_distribution(latent), subgenerator(latent)
    exposed = 1 .+ (1:length(α))
    sick = 1 + length(α) .+ (1:length(ill.states))
    recover = sick[state_index(ill, :recover)]
    die = sick[state_index(ill, :die)]
    infectious = setdiff(sick, (recover, die))

    function step!(du, u, β, t)
        new = β * u[1] * sum(u[infectious])
        du[1] = -new
        du[exposed] = S' * u[exposed] + new * α
        leaving = -dot(sum(S; dims = 2), u[exposed])
        du[sick] = ill.Q' * u[sick] + leaving * ill.init
        return nothing
    end
    start(share) = [1 - share; share * α; zeros(length(ill.states))]
    function run(β, share, stop)
        prob = ODEProblem(step!, start(share), (0.0, stop), β)
        return solve(prob, Tsit5(); abstol = 1.0e-10, reltol = 1.0e-10)
    end

    # With no transmission, a cohort infected together follows the tree.
    cohort = run(0.0, 1.0, 40.0)
    case = observed_distribution(
        sequential(:infect_onset => incubation, :onset_outcome => illness)
    )
    for t in (1.0, 5.0, 12.0, 30.0)
        @test cohort(t)[recover] + cohort(t)[die] ≈ cdf(case, t) atol = 1.0e-6
    end

    # With it, the outbreak reaches the final size for its reproduction number,
    # and deaths take the share the race gives them.
    R0, share = 2.5, 1.0e-6
    last_day = run(R0 / mean(illness), share, 400.0).u[end]
    infected = 1 - last_day[1]
    @test infected ≈ 1 - (1 - share) * exp(-R0 * infected) atol = 1.0e-6
    @test last_day[die] / infected ≈ probs(illness).die atol = 1.0e-6
end
