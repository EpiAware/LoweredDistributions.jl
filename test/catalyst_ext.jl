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
    using LoweredDistributions: linear_chain_reactions, reaction_system

    t = Catalyst.default_t()
    @species I(t) R(t)
    built = linear_chain_reactions(Gamma(3.0, 1.5), I, R; prefix = :I)
    @test string.(built.species) == ["I(t)", "I2(t)", "I3(t)"]
    @test length(built.reactions) == 3
    @test all(rx -> rx.rate ≈ 1 / 1.5, built.reactions)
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
    @test string.(built.species) == ["stage1(t)", "stage2(t)"]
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
