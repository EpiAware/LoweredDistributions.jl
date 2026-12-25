@testitem "linear_chain_reactions needs Catalyst" begin
    using LoweredDistributions
    using LoweredDistributions: linear_chain_reactions, reaction_system

    @test_throws ArgumentError linear_chain_reactions(1, 2, 3)
    @test_throws ArgumentError reaction_system(1, 2, 3)
    @test_throws ArgumentError LoweredDistributions.next_generation_matrices(
        1, 2, 3
    )
end

@testitem "reaction_system: the time from one species to the other is the delay" begin
    using LoweredDistributions, Distributions, Catalyst, OrdinaryDiffEqTsit5
    using LoweredDistributions: PhaseTypeDist, linear_chain_reactions,
        reaction_system

    t = Catalyst.default_t()
    @species I(t) R(t)
    # The share in `R` at each time, with everyone starting in `I`.
    function arrived(rs, times)
        u0 = [s => isequal(s, I) ? 1.0 : 0.0 for s in Catalyst.species(rs)]
        prob = ODEProblem(complete(rs), u0, (0.0, last(times)))
        return solve(prob, Tsit5(); reltol = 1.0e-10, abstol = 1.0e-12)(
            times; idxs = R
        ).u
    end

    times = [0.1, 1.0, 4.0, 12.0, 40.0]
    late_start = PhaseType([0.0, 1.0], [-5.0 0.0; 0.0 -0.3])
    for delay in (
            Gamma(3.0, 1.5), Exponential(2.0), Gamma(0.5, 2.0),
            Coxian([1.0, 0.4], [0.7, 1.0]), late_start,
        )
        rs = reaction_system(delay, I, R)
        law = delay isa Distribution ? lower(delay) : delay
        law = PhaseTypeDist(PhaseType(law), 1.0)
        @test arrived(rs, times) ≈ cdf.(law, times) atol = 1.0e-7
    end
    @test arrived(reaction_system(Gamma(3.0, 1.5), I, R), times) ≈
        cdf.(Gamma(3.0, 1.5), times) atol = 1.0e-7
end

@testitem "linear_chain_reactions: `from` is the first stage" begin
    using LoweredDistributions, Distributions, Catalyst
    using Catalyst.ModelingToolkitBase: getdefault
    using LoweredDistributions: linear_chain_reactions, reaction_system

    t = Catalyst.default_t()
    @species I(t) R(t)
    built = linear_chain_reactions(Gamma(3.0, 1.5), I, R; prefix = :I)
    @test string.(built.species) == ["I(t)", "I2(t)", "I3(t)"]
    @test length(built.reactions) == 3
    @test all(map(isequal, [r.rate for r in built.reactions], built.rates))
    @test string.(built.rates) == ["I_rate1", "I_rate2", "I_rate3"]
    @test getdefault.(built.rates) ≈ fill(1 / 1.5, 3)
    @test nameof(reaction_system(Gamma(3.0, 1.5), I, R; name = :x)) == :x
end

@testitem "linear_chain_reactions: a delay that starts in several stages" begin
    using LoweredDistributions, Catalyst
    using LoweredDistributions: linear_chain_reactions

    t = Catalyst.default_t()
    @species I(t) R(t)
    split_start = PhaseType([0.5, 0.5], [-1.0 0.5; 0.0 -2.0])
    @test_throws "initial_distribution" linear_chain_reactions(
        split_start, I, R
    )
    # Without `from`, every stage is a new species.
    built = linear_chain_reactions(split_start, R)
    @test string.(built.species) == ["to_R_stage1(t)", "to_R_stage2(t)"]
    @test length(built.reactions) == 3
end

@testitem "next_generation_matrices splits an SEIR network into F and V" begin
    using LoweredDistributions, Catalyst, LinearAlgebra
    using LoweredDistributions: next_generation_matrices

    rs = @reaction_network begin
        beta, S + I --> E + I
        sigma, E --> I
        gamma, I --> R
    end
    S, I, E, R = Catalyst.species(rs)
    beta, sigma, gamma = Catalyst.parameters(rs)
    values = Dict(S => 1.0, R => 0.0, beta => 0.5, sigma => 0.2, gamma => 0.25)
    m = next_generation_matrices(rs, [E, I], values)
    @test m.F == [0.0 0.5; 0.0 0.0]
    @test m.V == [0.2 0.0; -0.2 0.25]
    # R0 = beta S / gamma, the spectral radius of F V^-1.
    @test maximum(abs, eigvals(m.F * inv(m.V))) ≈ 0.5 / 0.25
    # The order of `infected` is the order of the rows and columns.
    swapped = next_generation_matrices(rs, [I, E], values)
    @test swapped.F == [0.0 0.0; 0.5 0.0]
    @test swapped.V == [0.25 -0.2; 0.0 0.2]
end

@testitem "next_generation_matrices V is the negated transpose of the sub-generator" begin
    using LoweredDistributions, Catalyst, Distributions, LinearAlgebra
    using LoweredDistributions: next_generation_matrices, MatrixExponential
    using LoweredDistributions: initial_distribution, subgenerator

    rs = @reaction_network begin
        beta, S + I --> E + I
        sigma, E --> I
        gamma, I --> R
    end
    S, I, E, R = Catalyst.species(rs)
    beta, sigma, gamma = Catalyst.parameters(rs)
    values = Dict(S => 1.0, R => 0.0, beta => 0.5, sigma => 0.2, gamma => 0.25)
    m = next_generation_matrices(rs, [E, I], values)
    # The latent stage then the infectious stage, as a phase-type chain.
    S_chain = [-0.2 0.2; 0.0 -0.25]
    @test m.V == -transpose(S_chain)
    # New infections enter the first stage and the infectiousness is the column
    # sum of F, so the normaliser of the generation time is R0.
    v = vec(sum(m.F; dims = 1))
    d = MatrixExponential([1.0, 0.0], -transpose(m.V), v)
    @test d.norm ≈ maximum(abs, eigvals(m.F * inv(m.V)))
end

@testitem "next_generation_matrices counts an infector consumed by infection" begin
    using LoweredDistributions, Catalyst
    using LoweredDistributions: next_generation_matrices

    rs = @reaction_network begin
        beta, S + I --> 2I
        gamma, I --> R
        mu, I --> 0
    end
    S, I, R = Catalyst.species(rs)
    beta, gamma, mu = Catalyst.parameters(rs)
    values = Dict(S => 100.0, R => 0.0, beta => 0.01, gamma => 0.2, mu => 0.05)
    m = next_generation_matrices(rs, [I], values)
    @test m.F == fill(1.0, 1, 1)
    @test m.V == fill(0.25, 1, 1)
end

@testitem "next_generation_matrices rejects bad input" begin
    using LoweredDistributions, Catalyst
    using LoweredDistributions: next_generation_matrices

    rs = @reaction_network begin
        beta, S + I --> E + I
        sigma, E --> I
        gamma, I --> R
    end
    S, I, E, R = Catalyst.species(rs)
    beta, sigma, gamma = Catalyst.parameters(rs)
    partial = Dict(S => 1.0)
    @test_throws ArgumentError next_generation_matrices(rs, [E, I], partial)
    other = @reaction_network begin
        k, A --> B
    end
    A = first(Catalyst.species(other))
    full = Dict(S => 1.0, R => 0.0, beta => 0.5, sigma => 0.2, gamma => 0.25)
    @test_throws ArgumentError next_generation_matrices(rs, [A], full)
end

@testitem "linear_chain_reactions: a tree's stages are named after its steps" begin
    using LoweredDistributions, ComposedDistributions, Distributions, Catalyst
    using LoweredDistributions: linear_chain_reactions

    t = Catalyst.default_t()
    @species E(t) I(t) admit_death_2(t)
    tree = sequential(
        :onset_admit => Gamma(2.0, 1.0), :admit_death => Gamma(3.0, 1.0)
    )
    named = lower(tree, CTMC)
    names(built) = string.(built.species)
    @test names(linear_chain_reactions(named, E, I)) == [
        "E(t)", "onset_admit_2(t)", "admit_death_1(t)", "admit_death_2(t)",
        "admit_death_3(t)",
    ]
    @test first(names(linear_chain_reactions(named, I))) == "onset_admit_1(t)"
    # A prefix numbers them, as for a delay with no names.
    @test names(linear_chain_reactions(named, E, I; prefix = :x)) ==
        ["E(t)", "x2(t)", "x3(t)", "x4(t)", "x5(t)"]
    @test_throws "has the name of the species" linear_chain_reactions(
        named, E, admit_death_2
    )
end

@testitem "next_generation_matrices at a time when a rate changes" begin
    using LoweredDistributions, Catalyst
    using LoweredDistributions: next_generation_matrices

    t = Catalyst.default_t()
    @species S(t) E(t) I(t) R(t)
    @parameters beta
    at(time) = Dict(S => 1.0, R => 0.0, beta => 0.5, t => time)
    network(rate) = complete(
        ReactionSystem(
            [
                Reaction(rate, [S, I], [E, I]), Reaction(0.2, [E], [I]),
                Reaction(0.25, [I], [R]),
            ], t; name = :seir
        )
    )
    seasonal = network(beta * (1 + 0.2 * sin(t)))
    m = next_generation_matrices(seasonal, [E, I], at(2.0))
    @test m.F ≈ [0.0 0.5 * (1 + 0.2 * sin(2.0)); 0.0 0.0]
    @test m.V ≈ [0.2 0.0; -0.2 0.25]
    lockdown = network(ifelse(t < 3, beta, beta / 2))
    F(time) = next_generation_matrices(lockdown, [E, I], at(time)).F[1, 2]
    @test F(2.0) ≈ 0.5
    @test F(4.0) ≈ 0.25
    @test_throws "the time `t`" next_generation_matrices(
        seasonal, [E, I], Dict(S => 1.0, R => 0.0, beta => 0.5)
    )
end

@testitem "linear_chain_rates: fit a network without building it again" begin
    using LoweredDistributions, Distributions, Catalyst, ForwardDiff
    using Catalyst.ModelingToolkitBase: getdefault, setp_oop
    using OrdinaryDiffEqTsit5
    using LoweredDistributions: ctmc, linear_chain_rates,
        linear_chain_reactions, next_generation_matrices

    t = Catalyst.default_t()
    @species S(t) I(t) R(t)
    @parameters β
    function outbreak(built)
        infect = [
            Reaction(β, [S, i], [I, i], [1, 1], isequal(i, I) ? [2] : [1, 1])
                for i in built.species if !isequal(i, I)
        ]
        push!(infect, Reaction(β, [S, I], [I], [1, 1], [2]))
        rs = complete(ReactionSystem([infect; built.reactions], t; name = :sir))
        u0 = [
            s => isequal(s, S) ? 0.99 : isequal(s, I) ? 0.01 : 0.0
                for s in Catalyst.species(rs)
        ]
        return rs, ODEProblem(rs, [u0; β => 0.6], (0.0, 20.0))
    end
    recovered(prob) = solve(
        prob, Tsit5(); reltol = 1.0e-9, abstol = 1.0e-11, save_everystep = false
    )[R][end]
    # The last starts in two stages, so its rates are those of a rebuilt chain.
    # The first stage of the third has no way out but to the next two, whose
    # rates do not sum to it exactly.
    branched(m) = ctmc(
        :a => (:b => 0.1 * m, :c => 0.2, :d => 0.3), :b => (:e => 1.0),
        :c => (:e => 2.0), :d => (:e => m)
    )
    for delay in (
            m -> Gamma(3.0, m), m -> Exponential(m), branched,
            m -> Gamma(0.5, m),
        )
        built = linear_chain_reactions(delay(1.5), I, R)
        _, prob = outbreak(built)
        set = setp_oop(prob, built.rates)
        refit(m) = recovered(
            remake(prob; p = set(prob, linear_chain_rates(delay(m), I, R)))
        )
        again(m) = recovered(
            last(outbreak(linear_chain_reactions(delay(m), I, R)))
        )
        @test refit(1.5) ≈ recovered(prob) rtol = 1.0e-10
        @test refit(2.5) ≈ again(2.5) rtol = 1.0e-7
        slope = (again(2.5 + 1.0e-3) - again(2.5 - 1.0e-3)) / 2.0e-3
        @test ForwardDiff.derivative(refit, 2.5) ≈ slope rtol = 1.0e-4
    end

    # Without `from`, the rates are those of the stages as they are.
    mixed = lower(Gamma(0.5, 2.0))
    built = linear_chain_reactions(mixed, R)
    @test linear_chain_rates(mixed, R) ≈ getdefault.(built.rates)
    @test string.(built.rates) == ["to_R_rate1", "to_R_rate2"]

    # The default rates stand in the matrices of the next generation.
    built = linear_chain_reactions(Gamma(2.0, 2.0), I, R)
    rs, _ = outbreak(built)
    at = Dict(S => 1.0, R => 0.0, β => 0.6)
    m = next_generation_matrices(rs, built.species, at)
    @test sum(m.F * inv(m.V); dims = 1)[1] ≈ 0.6 * 4.0
    faster = merge(at, Dict(built.rates .=> 1.0))
    m = next_generation_matrices(rs, built.species, faster)
    @test sum(m.F * inv(m.V); dims = 1)[1] ≈ 0.6 * 2.0
end

@testitem "reaction networks: two delays keep their own stages and rates" begin
    using LoweredDistributions, Distributions, Catalyst, OrdinaryDiffEqTsit5
    using LoweredDistributions: linear_chain_reactions

    t = Catalyst.default_t()
    @species E(t) I(t) R(t) D(t)
    latent = linear_chain_reactions(Gamma(2.0, 1.0), E, I)
    recovery = linear_chain_reactions(Exponential(4.0), I, R)
    death = linear_chain_reactions(Exponential(8.0), I, D)
    # Two ways to the same place need names of their own.
    relapse = linear_chain_reactions(Exponential(8.0), I, R; prefix = :late)
    parts = (latent, recovery, death, relapse)
    names = string.(reduce(vcat, [part.rates for part in parts]))
    @test allunique(names)
    @test names == [
        "E_to_I_rate1", "E_to_I_rate2", "I_to_R_rate1", "I_to_D_rate1",
        "late_rate1",
    ]
    both = linear_chain_reactions(Gamma(2.0, 1.0), I, R).species[2:end]
    @test isdisjoint(string.(both), string.(latent.species))

    rs = ReactionSystem(
        reduce(vcat, [part.reactions for part in parts]), t; name = :course
    )
    start = [
        s => isequal(s, E) ? 1.0 : 0.0 for s in Catalyst.species(complete(rs))
    ]
    final = solve(
        ODEProblem(complete(rs), start, (0.0, 200.0)), Tsit5();
        reltol = 1.0e-9, abstol = 1.0e-11
    )
    # Rates of 1/4 and 1/8 to `R`, and 1/8 to `D`.
    @test final[R][end] ≈ 0.75 rtol = 1.0e-6
    @test final[D][end] ≈ 0.25 rtol = 1.0e-6
end
