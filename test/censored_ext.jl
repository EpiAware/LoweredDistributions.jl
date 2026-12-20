@testitem "Censored extension: censored leaves lower their inner delay" begin
    using LoweredDistributions
    using CensoredDistributions: interval_censored, double_interval_censored,
        primary_censored
    using Distributions

    # The extension loads once CensoredDistributions is present.
    @test Base.get_extension(
        LoweredDistributions,
        :LoweredDistributionsCensoredDistributionsExt
    ) !== nothing

    # Censoring describes how a delay is observed, so the lowering is the one of
    # the delay inside, with the censoring dropped.
    d = Gamma(3.0, 1.5)
    expected = [s.rate for s in lower(d).stages]
    for c in (
            interval_censored(d, 1.0),
            double_interval_censored(d, Uniform(0.0, 1.0); interval = 1.0),
            primary_censored(d, Uniform(0.0, 1.0)),
        )
        l = lower(c)
        @test l isa ErlangChain
        @test [s.rate for s in l.stages] ≈ expected
    end

    # PhaseType keywords reach the inner fit.
    pt = lower(interval_censored(d, 1.0), PhaseType; phases = 5)
    @test size(pt.S, 1) == 5
end

@testitem "Censored extension: a refused wrapper inside is still refused" begin
    using LoweredDistributions
    using CensoredDistributions: interval_censored
    using Distributions

    # Truncation changes the law, so peeling the censoring does not skip it.
    @test_throws ArgumentError lower(
        interval_censored(truncated(Gamma(3.0, 1.5); upper = 10.0), 1.0)
    )
end
