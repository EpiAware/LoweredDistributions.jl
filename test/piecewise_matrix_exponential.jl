@testitem "MatrixExponential of a piecewise chain with equal multipliers is MatrixExponential" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: ctmc, subgenerator

    chain = ctmc(:a => (:b => 2.0), :b => (:done => 1.5))
    S = subgenerator(chain)
    c = 1.7
    pw = PiecewiseCTMC(chain, [1.0, 2.5], [c, c, c])
    d = MatrixExponential([1.0, 0.0], pw, [0.3, 1.0])
    @test d isa LoweredDistributions.PiecewiseMatrixExponential
    ref = MatrixExponential([1.0, 0.0], c .* S, [0.3, 1.0])
    @test ref isa MatrixExponential
    @test d.norm ≈ ref.norm rtol = 1.0e-12
    for t in (0.2, 1.0, 1.4, 3.0, 8.0)
        @test pdf(d, t) ≈ pdf(ref, t) rtol = 1.0e-10
        @test cdf(d, t) ≈ cdf(ref, t) atol = 1.0e-12
        @test logpdf(d, t) ≈ logpdf(ref, t) rtol = 1.0e-10
    end
end

@testitem "MatrixExponential of a piecewise chain with a change of speed" begin
    using LoweredDistributions, Distributions, Random
    using LoweredDistributions: ctmc

    chain = ctmc(:a => (:b => 2.0), :b => (:done => 1.5))
    pw = PiecewiseCTMC(chain, [1.0, 2.5], [1.0, 3.0, 0.4])
    d = MatrixExponential([1.0, 0.0], pw, [0.3, 1.0])
    # The density integrates to one and the cdf is its integral.
    h = 1.0e-4
    ts = 0.0:h:2.0
    w = [pdf(d, x) for x in ts]
    @test h * (sum(w) - (first(w) + last(w)) / 2) ≈ cdf(d, 2.0) rtol = 1.0e-6
    @test cdf(d, 80.0) ≈ 1.0 atol = 1.0e-9
    @test cdf(d, 0.0) == 0.0
    @test pdf(d, -1.0) == 0.0
    # A faster middle interval pulls the median below the slow chain's.
    slow = MatrixExponential(
        [1.0, 0.0], PiecewiseCTMC(chain, [1.0, 2.5], [1.0, 1.0, 1.0]),
        [0.3, 1.0]
    )
    @test cdf(d, 2.0) > cdf(slow, 2.0)
    # The quantile inverts the cdf and `rand` follows it.
    @test cdf(d, quantile(d, 0.5)) ≈ 0.5 atol = 1.0e-10
    @test quantile(d, 0.0) == 0.0
    @test quantile(d, 1.0) == Inf
    xs = [rand(Random.Xoshiro(2), d) for _ in 1:3]
    @test all(>(0), xs)
end

@testitem "MatrixExponential of a piecewise chain freezes the chain on a zero multiplier" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: ctmc

    chain = ctmc(:a => (:b => 2.0), :b => (:done => 1.5))
    pw = PiecewiseCTMC(chain, [1.0, 2.0], [1.0, 0.0, 1.0])
    d = MatrixExponential([1.0, 0.0], pw, [0.0, 1.0])
    # Nothing moves on [1, 2), so the weight carries on at its value at 1.
    @test pdf(d, 1.0) ≈ pdf(d, 1.5) rtol = 1.0e-12
    @test pdf(d, 1.5) ≈ pdf(d, 2.0) rtol = 1.0e-12
    @test cdf(d, 80.0) ≈ 1.0 atol = 1.0e-9
end

@testitem "MatrixExponential of a piecewise chain validates its arguments" begin
    using LoweredDistributions
    using LoweredDistributions: ctmc

    chain = ctmc(:a => (:b => 2.0), :b => (:done => 1.5))
    pw = PiecewiseCTMC(chain, [1.0], [1.0, 2.0])
    @test_throws ArgumentError MatrixExponential([1.0], pw, [0.0, 1.0])
    @test_throws ArgumentError MatrixExponential([1.0, 0.0], pw, [1.0])
    @test_throws ArgumentError MatrixExponential(
        [0.5, 0.0], pw, [0.0, 1.0]
    )
    @test_throws ArgumentError MatrixExponential(
        [1.0, 0.0], pw, [-1.0, 1.0]
    )
    @test_throws ArgumentError MatrixExponential(
        [1.0, 0.0], pw, [0.0, 0.0]
    )
    stopped = PiecewiseCTMC(chain, [1.0], [1.0, 0.0])
    @test_throws ArgumentError MatrixExponential(
        [1.0, 0.0], stopped, [0.0, 1.0]
    )
end

@testitem "a PiecewiseCTMC reads its base chain's transient block" begin
    using LoweredDistributions
    using LoweredDistributions: ctmc, subgenerator, initial_distribution

    chain = ctmc(:a => (:b => 2.0), :b => (:done => 1.5))
    pw = PiecewiseCTMC(chain, [1.0], [1.0, 2.0])
    @test subgenerator(pw) == subgenerator(chain)
    @test initial_distribution(pw) == initial_distribution(chain)
end

@testitem "MatrixExponential of a piecewise chain has the moments of equal multipliers" begin
    using LoweredDistributions, Distributions, Statistics
    using LoweredDistributions: ctmc, subgenerator

    chain = ctmc(:a => (:b => 2.0), :b => (:done => 1.5))
    S = subgenerator(chain)
    c = 1.7
    pw = PiecewiseCTMC(chain, [1.0, 2.5], [c, c, c])
    d = MatrixExponential([1.0, 0.0], pw, [0.3, 1.0])
    ref = MatrixExponential([1.0, 0.0], c .* S, [0.3, 1.0])
    @test mean(d) ≈ mean(ref) rtol = 1.0e-10
    @test var(d) ≈ var(ref) rtol = 1.0e-10
    @test std(d) ≈ std(ref) rtol = 1.0e-10
end

@testitem "MatrixExponential of a piecewise chain has the moments of its density" begin
    using LoweredDistributions, Distributions, Statistics
    using LoweredDistributions: ctmc

    chain = ctmc(:a => (:b => 2.0), :b => (:done => 1.5))
    for multipliers in ([1.0, 3.0, 0.4], [0.5, 2.0, 1.0], [2.0, 0.0, 1.5])
        pw = PiecewiseCTMC(chain, [1.0, 2.5], multipliers)
        d = MatrixExponential([1.0, 0.0], pw, [0.3, 1.0])
        # Midpoint rules on the density and on the survival function.
        h = 1.0e-4
        ts = (h / 2):h:100.0
        m1 = h * sum(t * pdf(d, t) for t in ts)
        m2 = h * sum(t^2 * pdf(d, t) for t in ts)
        @test mean(d) ≈ m1 rtol = 1.0e-6
        @test var(d) ≈ m2 - m1^2 rtol = 1.0e-6
        @test mean(d) ≈ h * sum(ccdf(d, t) for t in ts) rtol = 1.0e-6
    end
end

@testitem "the moments of a piecewise chain with no breaks match its single interval" begin
    using LoweredDistributions, Distributions, Statistics
    using LoweredDistributions: ctmc, subgenerator

    chain = ctmc(:a => (:b => 2.0), :b => (:done => 1.5))
    pw = PiecewiseCTMC(chain, Float64[], [2.0])
    d = MatrixExponential([1.0, 0.0], pw, [0.3, 1.0])
    ref = MatrixExponential(
        [1.0, 0.0], 2.0 .* subgenerator(chain), [0.3, 1.0]
    )
    @test mean(d) ≈ mean(ref) rtol = 1.0e-12
    @test var(d) ≈ var(ref) rtol = 1.0e-12
end

@testitem "MatrixExponential of a piecewise chain with a fitted break" begin
    using LoweredDistributions, Distributions, ForwardDiff
    using LoweredDistributions: ctmc

    chain = ctmc(:a => (:b => 1.2), :b => (:done => 1.5))
    law(b) = MatrixExponential(
        [1.0, 0.0], PiecewiseCTMC(chain, [1.0, b], [1.0, 0.5, 2.0]), [0.5, 1.0]
    )
    for f in (pdf, logpdf, cdf, ccdf, logccdf), t in (0.7, 1.4, 3.0)
        slope = (f(law(2.0 + 1.0e-5), t) - f(law(2.0 - 1.0e-5), t)) / 2.0e-5
        @test ForwardDiff.derivative(b -> f(law(b), t), 2.0) ≈ slope rtol =
            1.0e-6
    end
    @test cdf(law(2.0), 1.4) + ccdf(law(2.0), 1.4) ≈ 1
end
