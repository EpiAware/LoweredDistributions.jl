# Laws of stages after a uniform window, as for a delay counted in days.

@testitem "stages after a uniform window: against an exact sum" begin
    using LoweredDistributions, Distributions, ConvolvedDistributions, Test
    using LoweredDistributions: PhaseTypeDist

    # The integral of the cdf of a time that is after `t` when fewer than `k`
    # events of rate `r` have happened, in extended precision.
    function area(k, r, t)
        t <= 0 && return big(0.0)
        after(j) = 1 - sum(
            (big(r) * t)^i * exp(-big(r) * t) / factorial(big(i)) for i in 0:j
        )
        return big(t) - sum(after(j) for j in 0:(k - 1)) / big(r)
    end
    function check(k, r, from, width)
        law = PhaseTypeDist(lower(Gamma(float(k), 1 / r), PhaseType), 1.0)
        for d in (
                convolved(law, Uniform(from, from + width)),
                convolved(Uniform(from, from + width), law),
            )
            times = from .+ width .* [0.01, 0.5, 1.0, 1.1, 3.0, 20.0]
            chances = map(times) do x
                y = big(x) - big(from)
                (area(k, r, y) - area(k, r, y - big(width))) / big(width)
            end
            for (x, chance) in zip(times, chances)
                @test cdf(d, x) ≈ chance rtol = 1.0e-10
                @test logcdf(d, x) ≈ log(chance) rtol = 1.0e-9
                @test ccdf(d, x) ≈ 1 - chance rtol = 1.0e-9 atol = 1.0e-14
                @test logccdf(d, x) ≈ log1p(-chance) rtol = 1.0e-8
            end
            # Together, out of order and with a repeat.
            order = [3, 1, 2, 4, 4, 6, 5]
            @test cdf(d, times[order]) ≈ chances[order] rtol = 1.0e-10
            @test mean(d) ≈ k / r + from + width / 2
            @test var(d) ≈ k / r^2 + width^2 / 12
        end
    end
    setprecision(BigFloat, 1024) do
        for k in (1, 3, 12), r in (0.2, 3.0), from in (0.0, -2.0),
                width in (1.0, 7.0)

            check(k, r, from, width)
        end
    end
end

@testitem "stages after a uniform window: density, quantile and edges" begin
    using LoweredDistributions, Distributions, ConvolvedDistributions, Test
    using LoweredDistributions: PhaseTypeDist
    using Random

    stages = PhaseTypeDist(lower(Gamma(3.0, 2.0), PhaseType), 1.0)
    d = convolved(Uniform(1.0, 3.0), stages)
    for x in (1.2, 2.9, 3.1, 8.0, 60.0)
        # The density is the chance of having started within the window.
        slope = (ccdf(stages, x - 3) - ccdf(stages, x - 1)) / 2
        @test pdf(d, x) ≈ slope rtol = 1.0e-7
        @test logpdf(d, x) ≈ log(slope) rtol = 1.0e-7
        @test quantile(d, cdf(d, x)) ≈ x rtol = 1.0e-5
    end
    @test cdf(d, [-Inf, 0.0, 1.0, Inf]) == [0, 0, 0, 1]
    @test logpdf(d, 0.9) == -Inf
    @test logcdf(d, 1.0) == -Inf
    @test logccdf(d, 0.0) == 0
    @test logccdf(d, Inf) == -Inf
    # Where the chance itself underflows its log does not.
    @test isfinite(logccdf(d, 5000.0)) && isfinite(logpdf(d, 5000.0))
    draws = rand(Xoshiro(1), d, 100_000)
    for x in (2.0, 5.0, 12.0)
        @test count(<=(x), draws) / 100_000 ≈ cdf(d, x) atol = 0.006
    end
end

@testitem "stages after a uniform window: an event that may not occur" begin
    using LoweredDistributions, Distributions, ConvolvedDistributions, Test
    using LoweredDistributions: PhaseTypeDist

    pt = lower(Gamma(2.0, 1.5), PhaseType)
    sure, unsure = PhaseTypeDist(pt, 1.0), PhaseTypeDist(pt, 0.3)
    window = Uniform(0.0, 1.0)
    d, all = convolved(unsure, window), convolved(sure, window)
    for x in (0.5, 1.0, 4.0, Inf)
        @test cdf(d, x) ≈ 0.3 * cdf(all, x)
        @test ccdf(d, x) ≈ 1 - 0.3 * cdf(all, x)
        @test logccdf(d, x) ≈ log1p(-0.3 * cdf(all, x))
        @test pdf(d, x) ≈ 0.3 * pdf(all, x)
    end
    @test cdf(d, [0.5, 4.0, Inf]) ≈ 0.3 .* cdf(all, [0.5, 4.0, Inf])
    @test quantile(d, 0.5) == Inf
end

@testitem "stages after a uniform window: daily chances" begin
    using LoweredDistributions, Distributions, CensoredDistributions, Test
    using LoweredDistributions: PhaseTypeDist

    day = Uniform(0.0, 1.0)
    delay = Gamma(3.0, 2.0)
    daily(law) = interval_censored(primary_censored(law, day), 1.0)
    stages = daily(PhaseTypeDist(lower(delay, PhaseType), 1.0))
    @test pdf(stages, 0:50) ≈ pdf(daily(delay), 0:50) rtol = 1.0e-10
    @test pdf(stages, 0:50) ≈ [pdf(stages, t) for t in 0:50] rtol = 1.0e-10
    @test logpdf(stages, 0:50) ≈ logpdf(daily(delay), 0:50) rtol = 1.0e-8
    @test sum(pdf(stages, 0:300)) ≈ 1
    @test (@inferred pdf(stages, 0:50)) isa Vector{Float64}
end

@testitem "stages after a uniform window: a stage far faster than the rest" begin
    using LoweredDistributions, Distributions, CensoredDistributions, Test
    using LoweredDistributions: PhaseTypeDist

    # Two stages that take no time to speak of leave the Gamma after them.
    after = Gamma(3.0, 0.7312345)
    slow = inv(scale(after))
    daily(law) = double_interval_censored(law, Uniform(0, 1); interval = 1)
    function law(mean_time)
        fast = 2 / mean_time
        S = zeros(5, 5)
        for (i, rate) in enumerate((fast, fast, slow, slow, slow))
            S[i, i] = -rate
            i < 5 && (S[i, i + 1] = rate)
        end
        return daily(PhaseTypeDist(PhaseType([1.0, 0, 0, 0, 0], S), 1.0))
    end
    @test pdf(law(1.0e-9), 0:12) ≈ pdf(daily(after), 0:12) rtol = 1.0e-7
    @test logpdf(law(1.0e-9), 0:12) ≈ logpdf(daily(after), 0:12) rtol = 1.0e-7
    # Past this a gradient would be wrong with no sign of it.
    for mean_time in (1.0e-12, 1.0e-15, 1.0e-65), f in (pdf, logpdf)
        @test_throws "one stage is far shorter" f(law(mean_time), 0:12)
    end
end
