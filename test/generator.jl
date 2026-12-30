@testitem "_generator(::CTMC) returns Q and a first-state indicator" begin
    using LoweredDistributions
    using LoweredDistributions: ctmc

    m = ctmc(:a => (:b => 1.0), :b => (:a => 0.5))
    gen = LoweredDistributions._generator(m)
    @test gen.Q === m.Q
    @test gen.u0 == [1.0, 0.0]
end

@testitem "_generator(::AbstractChainTrick) extends S with an absorbing state" begin
    using LoweredDistributions, Distributions

    chain = lower(Gamma(3.0, 1.5))         # ErlangChain, 3 compartments
    gen = LoweredDistributions._generator(chain)
    @test size(gen.Q) == (4, 4)
    pt = PhaseType(chain)
    @test gen.Q[1:3, 1:3] == pt.S
    # Every row sums to zero: a full generator, not a bare sub-generator.
    for i in 1:4
        @test sum(gen.Q[i, :]) ≈ 0 atol = 1.0e-10
    end
    @test gen.u0 == [1.0, 0.0, 0.0, 0.0]
end

@testitem "subgenerator and initial_distribution read every lowering" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: subgenerator, initial_distribution, ctmc

    chain = lower(Gamma(3.0, 1.5))
    pt = PhaseType(chain)
    @test subgenerator(chain) == pt.S
    @test initial_distribution(chain) == pt.α
    @test subgenerator(pt) == pt.S
    @test initial_distribution(pt) == pt.α
    @test subgenerator(Coxian(chain)) == pt.S

    m = ctmc(:a => (:b => 1.0, :x => 2.0), :b => (:x => 3.0))
    @test subgenerator(m) == [-3.0 1.0; 0.0 -3.0]
    @test initial_distribution(m) == [1.0, 0.0]
end

@testitem "initial_distribution of a CTMC drops absorbing mass" begin
    using LoweredDistributions
    using LoweredDistributions: subgenerator, initial_distribution, ctmc

    m = ctmc(
        :a => (:b => 1.0, :x => 2.0), :b => (:x => 3.0);
        init = (a = 0.5, x = 0.5)
    )
    @test subgenerator(m) == [-3.0 1.0; 0.0 -3.0]
    @test initial_distribution(m) == [0.5, 0.0]
    @test sum(initial_distribution(m)) < 1
end
