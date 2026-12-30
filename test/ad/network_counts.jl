# Gradients through the expected counts of a Catalyst network.
#
# `course` has a delay, then a draw between two ways out, one of them with a
# plain rate. `race` has two delays that race. `groups` has two groups with
# delays of their own. Each fits every number the counts read, the first case
# and a change in contact, all at once.
#
# The slopes to compare with come from the same model as loops, with integrals
# as sums over a fine grid.

@testmodule CountGradients begin
    using LoweredDistributions, Catalyst, ComposableRecurrences
    using CensoredDistributions, ComposedDistributions, ConvolvedDistributions
    using DifferentiationInterface: gradient
    using LoweredDistributions: Expectation
    using LoweredDistributions.Distributions: Erlang, Exponential, Gamma,
        LogNormal, ccdf, pdf

    @parameters θ τ p
    const COURSE = lower(
        @reaction_network(
            begin
                b, S + I --> E + I
                waits, E --> I, [delay = $(Erlang(2, θ))]
                waits, I --> D, [delay = $(Erlang(3, τ)), share = $p]
                waits, I --> R, [
                        delay = $(LogNormal(1.4, 0.5)), share = 1 - $p,
                    ]
                γ, D --> B
            end
        ), Expectation; max_delay = 60
    )
    const RACE = lower(
        @reaction_network(
            begin
                b, S + I --> E + I
                waits, E --> I, [delay = $(Erlang(2, θ))]
                waits, I --> D, [delay = $(Erlang(3, τ))]
                waits, I --> R, [delay = $(LogNormal(1.4, 0.5))]
            end
        ), Expectation; max_delay = 60
    )
    const GROUPS = lower(
        @reaction_network(
            begin
                b, S1 + I1 --> E1 + I1
                a * b, S1 + I2 --> E1 + I2
                a * b, S2 + I1 --> E2 + I1
                0.7 * b, S2 + I2 --> E2 + I2
                waits, E1 --> I1, [delay = $(Erlang(2, θ))]
                waits, E2 --> I2, [delay = $(LogNormal(1.0, 0.4))]
                waits, I1 --> R1, [delay = $(Erlang(3, τ))]
                γ, I2 --> R2
            end
        ), Expectation; max_delay = 60
    )

    contact(c) = [day < 12 ? one(c) : c for day in 1:24]
    score(new, later...) =
        sum(abs2, new) / 1000 + sum(y -> sum(sqrt, y .+ 1), later)
    function course(x)
        daily = COURSE(
            (;
                S = 1000 * x[1], b = x[2] / 1000, θ = x[3], τ = x[4],
                p = x[5], γ = x[6],
            )
        )
        new = daily.E(contact(x[7]); history = [x[8]])
        return score(new, daily.D(new), daily.R(new), daily.B(new))
    end
    function race(x)
        daily = RACE(
            (; S = 1000 * x[1], b = x[2] / 1000, θ = x[3], τ = x[4])
        )
        new = daily.E(contact(x[5]); history = [x[6]])
        return score(new, daily.D(new), daily.R(new))
    end
    function groups(x)
        daily = GROUPS(
            (;
                S1 = 1000 * x[1], S2 = 500 * x[2], b = x[3] / 1000, a = x[4],
                θ = x[5], τ = x[6], γ = x[7],
            )
        )
        new = daily.E(
            permutedims([contact(x[8]) contact(x[8])]);
            history = [x[9]; 2 * x[9];;]
        )
        return score(new, daily.R(new))
    end

    # --- The same as loops ---

    # The integral of `f` against a triangle around lag n, the share of the
    # pairs of times in two days that are so far apart.
    const FINE = 1 / 400
    over_lags(f) = map(0:60) do n
        return sum((max(n - 1, 0) + FINE / 2):FINE:(n + 1)) do t
            return f(t) * (1 - abs(t - n)) * FINE
        end
    end
    after(x, y) = [sum(x[k] * y[n + 1 - k] for k in 1:n) for n in eachindex(x)]

    # New infections by day. `infects[h]` is how long people of group `h` have
    # been infectious on each lag, and `K[g, h]` whom they infect.
    function outbreak(K, infects, pools, contact, first_cases)
        left, all_new = copy(pools), [first_cases]
        for c in contact
            day = length(all_new) + 1
            earlier = [
                sum(1:(day - 1)) do s
                    return all_new[s][h] * infects[h][day - s + 1]
                end for h in eachindex(pools)
            ]
            new = zero(left)
            for _ in 1:200
                pressure = K * (earlier + first.(infects) .* new)
                new = left .* (1 .- exp.(-c .* pressure))
            end
            left -= new
            push!(all_new, new)
        end
        return reduce(hcat, all_new[2:end])
    end
    follow(new, masses) = [
        sum(new[t - n + 1] * masses[n] for n in 1:t) for t in eachindex(new)
    ]
    function course_byhand(x)
        E, D, R = Gamma(2, x[3]), Gamma(3, x[4]), LogNormal(1.4, 0.5)
        onset = over_lags(t -> pdf(E, t))
        time = after(
            onset, over_lags(
                t -> x[5] * ccdf(D, t) + (1 - x[5]) * ccdf(R, t)
            )
        )
        new = vec(
            outbreak(
                fill(x[2] / 1000, 1, 1), [time], [1000 * x[1]], contact(x[7]),
                [x[8]]
            )
        )
        died = after(onset, x[5] * over_lags(t -> pdf(D, t)))
        recovered = after(onset, (1 - x[5]) * over_lags(t -> pdf(R, t)))
        buried = after(died, over_lags(t -> x[6] * exp(-x[6] * t)))
        return score(
            new, follow(new, died), follow(new, recovered), follow(new, buried)
        )
    end
    function race_byhand(x)
        E, D, R = Gamma(2, x[3]), Gamma(3, x[4]), LogNormal(1.4, 0.5)
        onset = over_lags(t -> pdf(E, t))
        time = after(onset, over_lags(t -> ccdf(D, t) * ccdf(R, t)))
        new = vec(
            outbreak(
                fill(x[2] / 1000, 1, 1), [time], [1000 * x[1]], contact(x[5]),
                [x[6]]
            )
        )
        died = after(onset, over_lags(t -> pdf(D, t) * ccdf(R, t)))
        recovered = after(onset, over_lags(t -> pdf(R, t) * ccdf(D, t)))
        return score(new, follow(new, died), follow(new, recovered))
    end
    function groups_byhand(x)
        onset = (
            over_lags(t -> pdf(Gamma(2, x[5]), t)),
            over_lags(t -> pdf(LogNormal(1.0, 0.4), t)),
        )
        ends = (Gamma(3, x[6]), Exponential(1 / x[7]))
        times = map((o, d) -> after(o, over_lags(t -> ccdf(d, t))), onset, ends)
        new = outbreak(
            x[3] / 1000 * [1 x[4]; x[4] 0.7], collect(times),
            [1000 * x[1], 500 * x[2]], contact(x[8]), [x[9], 2 * x[9]]
        )
        over = map((o, d) -> after(o, over_lags(t -> pdf(d, t))), onset, ends)
        return score(
            new, [follow(new[1, :], over[1])'; follow(new[2, :], over[2])']
        )
    end

    # Each score, the same as loops, and where to try them.
    const CASES = (
        (
            course, course_byhand, (
                [1.0, 0.5, 1.5, 2.0, 0.3, 0.2, 0.6, 5.0],
                [2.0, 0.2, 0.7, 1.2, 0.6, 1.5, 1.3, 8.0],
            ),
        ),
        (
            race, race_byhand,
            ([1.0, 0.5, 1.5, 2.0, 0.6, 5.0], [2.0, 0.2, 0.7, 1.2, 1.3, 8.0]),
        ),
        (
            groups, groups_byhand, (
                [1.0, 1.2, 0.3, 0.4, 1.5, 2.0, 0.2, 0.6, 5.0],
                [2.0, 0.7, 0.1, 1.4, 0.7, 1.2, 0.4, 1.3, 3.0],
            ),
        ),
    )
    const SLOPES = map(CASES) do (_, by_loops, points)
        return map(points) do x
            h = 1.0e-4
            return map(eachindex(x)) do i
                step = [j == i ? h : 0.0 for j in eachindex(x)]
                return (by_loops(x + step) - by_loops(x - step)) / 2h
            end
        end
    end
    function gradients_are_right(backend)
        return all(zip(CASES, SLOPES)) do ((f, _, points), slopes)
            return all(zip(points, slopes)) do (x, slope)
                return isapprox(gradient(f, backend, x), slope; rtol = 1.0e-4)
            end
        end
    end
end

@testitem "counts of a network: values" tags = [:ad, :forwarddiff] setup = [
    CountGradients,
] begin
    for (f, by_loops, points) in CountGradients.CASES, x in points
        @test f(x) ≈ by_loops(x) rtol = 1.0e-5
    end
end

@testitem "counts of a network: ForwardDiff" tags = [
    :ad, :forwarddiff,
] setup = [CountGradients] begin
    using ADTypes, ForwardDiff
    @test CountGradients.gradients_are_right(AutoForwardDiff())
end

@testitem "counts of a network: ReverseDiff" tags = [
    :ad, :reversediff,
] setup = [CountGradients] begin
    using ADTypes, ReverseDiff
    @test CountGradients.gradients_are_right(AutoReverseDiff())
end

@testitem "counts of a network: ReverseDiff, compiled" tags = [
    :ad, :reversediff_compiled,
] setup = [CountGradients] begin
    using ADTypes, ForwardDiff, ReverseDiff
    @test CountGradients.gradients_are_right(AutoReverseDiff(; compile = true))
    # A tape recorded at one point is right at another.
    for (f, _, (recorded, x)) in CountGradients.CASES
        tape = ReverseDiff.compile(ReverseDiff.GradientTape(f, recorded))
        @test ReverseDiff.gradient!(zero(x), tape, x) ≈
            ForwardDiff.gradient(f, x)
    end
end

@testitem "counts of a network: Enzyme forward" tags = [
    :ad, :enzyme, :enzyme_forward,
] setup = [CountGradients] begin
    using ADTypes, Enzyme
    backend = AutoEnzyme(; mode = Enzyme.Forward)
    @test CountGradients.gradients_are_right(backend)
end

@testitem "counts of a network: Enzyme reverse" tags = [
    :ad, :enzyme, :enzyme_reverse,
] setup = [CountGradients] begin
    using ADTypes, Enzyme
    backend = AutoEnzyme(; mode = Enzyme.Reverse)
    @test CountGradients.gradients_are_right(backend)
end

@testitem "counts of a network: Mooncake forward" tags = [
    :ad, :mooncake, :mooncake_forward,
] setup = [CountGradients] begin
    using ADTypes, Mooncake
    @test CountGradients.gradients_are_right(AutoMooncakeForward())
end

@testitem "counts of a network: Mooncake reverse" tags = [
    :ad, :mooncake, :mooncake_reverse,
] setup = [CountGradients] begin
    using ADTypes, Mooncake
    @test CountGradients.gradients_are_right(AutoMooncake())
end
