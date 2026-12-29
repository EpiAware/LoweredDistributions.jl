# Delays written on the reactions of a Catalyst network.

@testsnippet DelayNetworks begin
    using LoweredDistributions, Distributions, Catalyst, OrdinaryDiffEqTsit5

    latent, infectious = Gamma(2.0, 1.5), Gamma(3.0, 1.6)
    name(x) = Catalyst.getname(x)
    names_of(xs) = Symbol.(name.(xs))
    # Everything starts at 0 but the species in `start`.
    function at_start(model, start)
        return [s => get(start, name(s), 0.0) for s in species(model)]
    end
    function run(model, start, stop, values = [])
        u0 = at_start(model, start)
        given = isempty(values) ? u0 : [u0; values]
        prob = ODEProblem(model, given, (0.0, stop))
        return solve(prob, Tsit5(); abstol = 1.0e-10, reltol = 1.0e-10)
    end
    lines(model) = string.(reactions(model))
end

@testitem "delays on reactions: an SEIR as written by hand" setup = [
    DelayNetworks,
] begin
    seir = @reaction_network begin
        b / N, S + I --> E + I
        waits, E --> I, [delay = $latent]
        waits, I --> R, [delay = $infectious]
    end
    model = lower(seir)
    @test names_of(species(model)) == [:S, :I_1, :I_2, :I_3, :E_1, :E_2, :R]
    @test names_of(parameters(model)) == [
        :b, :N, :E_to_I_rate1, :E_to_I_rate2, :I_to_R_rate1, :I_to_R_rate2,
        :I_to_R_rate3,
    ]

    # Every stage as an equation, with no network.
    function byhand!(du, u, p, t)
        S, E1, E2, I1, I2, I3, R = u
        new = 0.35 / 1000 * S * (I1 + I2 + I3)
        a, c = 1 / 1.5, 1 / 1.6
        du .= (
            -new, new - a * E1, a * (E1 - E2), a * E2 - c * I1,
            c * (I1 - I2), c * (I2 - I3), c * I3,
        )
        return nothing
    end
    u0 = [950.0, 0, 0, 50, 0, 0, 0]
    hand = solve(
        ODEProblem(byhand!, u0, (0.0, 40.0)), Tsit5();
        abstol = 1.0e-10, reltol = 1.0e-10
    )
    sol = run(
        model, Dict(:S => 950.0, :I_1 => 50.0), 40.0, [:b => 0.35, :N => 1000]
    )
    for t in (5.0, 15.0, 40.0)
        u = hand(t)
        @test sol(t; idxs = model.S) ≈ u[1] rtol = 1.0e-7
        # The species of the network is the sum of its stages.
        @test sol(t; idxs = model.E) ≈ u[2] + u[3] rtol = 1.0e-7
        @test sol(t; idxs = model.I) ≈ sum(u[4:6]) rtol = 1.0e-7
    end

    # The network as written can't be solved, as nothing gives `waits`.
    start = [:S => 950.0, :E => 0.0, :I => 50.0, :R => 0.0]
    @test_throws "waits" ODEProblem(
        seir, [start; :b => 0.35; :N => 1000.0], (0.0, 40.0)
    )
    # A network with no delays is left as it is.
    @test lower(model) === model
end

@testitem "delays on reactions: the time to the end is the delay" setup = [
    DelayNetworks,
] begin
    # One person waits, so the share who are out is the distribution function.
    for (delay, law) in (
            (Gamma(3.0, 1.5), Gamma(3.0, 1.5)),
            (Exponential(2.0), Exponential(2.0)),
        )
        model = lower(
            @reaction_network begin
                waits, I --> R, [delay = $delay]
            end
        )
        sol = run(model, Dict(:I_1 => 1.0), 20.0)
        for t in (0.5, 3.0, 20.0)
            @test sol(t; idxs = model.R) ≈ cdf(law, t) atol = 1.0e-7
        end
    end
    # More variable than an exponential, with the mean and variance of its own.
    delay = Gamma(0.5, 2.0)
    model = lower(
        @reaction_network begin
            waits, I --> R, [delay = $delay]
        end
    )
    sol = run(model, Dict(:I_1 => 1.0), 200.0)
    out(t) = 1 - sol(t; idxs = model.R)
    ts = 0.0:0.01:200.0
    area(f) = 0.01 * (sum(f, ts) - (f(first(ts)) + f(last(ts))) / 2)
    @test area(out) ≈ 1.0 rtol = 1.0e-3
    @test 2 * area(t -> t * out(t)) - 1 ≈ var(delay) rtol = 1.0e-3
end

@testitem "delays on reactions: two delays out of a species race" setup = [
    DelayNetworks,
] begin
    toicu, home = Gamma(2.0, 6.0), Gamma(3.0, 2.0)
    model = lower(
        @reaction_network begin
            waits, W --> ICU, [delay = $toicu]
            waits, W --> Home, [delay = $home]
        end
    )
    sol = run(model, Dict(:W_1 => 1.0), 300.0)
    # The chance that one is first, by adding up over when it happens.
    ts = 0.0025:0.005:300.0
    first_by(t) = 0.005 * sum(
        s -> pdf(toicu, s) * ccdf(home, s), Iterators.takewhile(<(t), ts)
    )
    @test sol(300.0; idxs = model.ICU) ≈ first_by(300.0) rtol = 1.0e-5
    @test sol(6.0; idxs = model.ICU) ≈ first_by(6.0) rtol = 1.0e-3
    @test sol(6.0; idxs = model.W) ≈ ccdf(toicu, 6.0) * ccdf(home, 6.0) rtol =
        1.0e-7
end

@testitem "delays on reactions: shares split one stay" setup = [
    DelayNetworks,
] begin
    ward, icu = Gamma(2.0, 3.0), Gamma(3.0, 2.0)
    model = lower(
        @reaction_network begin
            waits, W --> ICU + toICU, [delay = $ward, share = 0.3]
            waits, W --> Home, [delay = $ward, share = 0.7]
            waits, ICU --> W, [delay = $icu, share = 0.8]
            waits, ICU --> Death, [delay = $icu, share = 0.2]
        end
    )
    sol = run(model, Dict(:W_1 => 1.0), 1000.0)
    # Everyone leaves the ward for good with 0.7 + 0.3 (0.2 + 0.8 ...).
    @test sol(1000.0; idxs = model.Home) ≈ 0.7 / (1 - 0.3 * 0.8) rtol = 1.0e-7
    @test sol(1000.0; idxs = model.Death) ≈ 0.06 / (1 - 0.3 * 0.8) rtol =
        1.0e-7
    @test sol(1000.0; idxs = model.toICU) ≈ 0.3 / (1 - 0.3 * 0.8) rtol = 1.0e-7

    # A share can be a parameter.
    model = lower(
        @reaction_network begin
            @parameters severe
            waits, W --> ICU, [delay = $ward, share = severe]
            waits, W --> Home, [delay = $ward, share = 1 - severe]
        end
    )
    sol = run(model, Dict(:W_1 => 1.0), 12.0, [:severe => 0.2])
    @test sol(12.0; idxs = model.ICU) ≈ 0.2 * cdf(ward, 12.0) rtol = 1.0e-7
end

@testitem "delays on reactions: the scale can be a parameter" setup = [
    DelayNetworks,
] begin
    @parameters θ m
    model = lower(
        @reaction_network begin
            waits, E --> I, [delay = $(Erlang(3, θ))]
            waits, I --> R, [delay = $(Gamma(2.0, m / 2; check_args = false))]
        end
    )
    @test names_of(parameters(model)) == [:θ, :m]
    for (scale, mean) in ((1.5, 4.0), (0.7, 9.0))
        sol = run(model, Dict(:E_1 => 1.0), 5.0, [:θ => scale, :m => mean])
        @test 1 - sol(5.0; idxs = model.E) ≈ cdf(Gamma(3.0, scale), 5.0) rtol =
            1.0e-7
    end
    @test_throws "whole number as its shape" lower(
        @reaction_network begin
            waits, E --> I, [delay = $(Gamma(m, 2.0; check_args = false))]
        end
    )
end

@testitem "delays on reactions: who keeps their stage" setup = [
    DelayNetworks,
] begin
    # Someone who infects stays where they are, and the new case starts.
    model = lower(
        @reaction_network begin
            b, S + I --> 2I
            m, I --> 0
            waits, I --> R, [delay = $latent]
        end
    )
    @test lines(model) == [
        "b, S + I_1 --> 2*I_1", "b, S + I_2 --> I_1 + I_2", "m, I_1 --> ∅",
        "m, I_2 --> ∅", "I_to_R_rate1, I_1 --> I_2", "I_to_R_rate2, I_2 --> R",
    ]

    # Two places with one delay, and people who move between them.
    places(keep) = @reaction_network begin
        v, A --> B, [keep_stage = $keep]
        waits, A --> R, [delay = $latent, delay_name = "stay"]
        waits, B --> R, [delay = $latent, delay_name = "stay"]
    end
    start, stop = Dict(:A_1 => 1.0), 6.0
    moved = lower(places(true))
    @test names_of(parameters(moved)) == [:v, :stay_rate1, :stay_rate2]
    # Moving makes no difference to when people leave.
    sol = run(moved, start, stop, [:v => 0.4])
    @test sol(stop; idxs = moved.R) ≈ cdf(latent, stop) rtol = 1.0e-7
    # Starting again does.
    again = lower(places(false))
    sol = run(again, start, stop, [:v => 0.4])
    @test sol(stop; idxs = again.R) < cdf(latent, stop) - 0.03

    # With the same delay it could be either, so it has to be said.
    @test_throws "keep_stage = true" lower(
        @reaction_network begin
            v, A --> B
            waits, A --> R, [delay = $latent]
            waits, B --> R, [delay = $latent]
        end
    )
    # With another delay whoever arrives starts it.
    model = lower(
        @reaction_network begin
            v, A --> B
            waits, A --> R, [delay = $latent]
            waits, B --> R, [delay = $infectious]
        end
    )
    @test "v, A_2 --> B_1" in lines(model)
end

@testitem "delays on reactions: one person at a time, exactly" setup = [
    DelayNetworks,
] begin
    using JumpProcesses, LinearAlgebra, Statistics

    b, stop, runs = 0.3, 8.0, 20_000
    period = Gamma(2.0, 2.0)
    model = lower(
        @reaction_network begin
            b, S + I --> 2I
            waits, I --> R, [delay = $period]
        end
    )
    # Three susceptible and one case: the chance of every state (S, I1, I2) by
    # the matrix exponential of the chain written out by hand.
    states = [
        (s, i, j) for s in 0:3 for i in 0:4 for j in 0:4 if s + i + j <= 4
    ]
    Q, where_is = zeros(length(states), length(states)), Dict(
            s => k for (k, s) in enumerate(states)
        )
    for (k, (s, i, j)) in enumerate(states)
        for (rate, to) in (
                (b * s * (i + j), (s - 1, i + 1, j)),
                (i / 2.0, (s, i - 1, j + 1)), (j / 2.0, (s, i, j - 1)),
            )
            iszero(rate) && continue
            Q[k, where_is[to]] += rate
            Q[k, k] -= rate
        end
    end
    chances = exp(Q * stop)[where_is[(3, 1, 0)], :]
    exact = sum(p * s for (p, (s, _, _)) in zip(chances, states))

    u0 = [:S => 3, :I_1 => 1, :I_2 => 0, :R => 0]
    jumps = JumpProblem(
        model, [u0; :b => b], (0.0, stop); save_positions = (false, false)
    )
    left = [
        solve(jumps, SSAStepper(); seed)(stop; idxs = model.S)
            for seed in 1:runs
    ]
    # Four standard errors, which chance passes one time in 16,000.
    error = std(left) / sqrt(runs)
    @test abs(mean(left) - exact) < 4 * error
    # The ODE is not the mean of a small group: it differs for a real reason.
    ode = run(model, Dict(:S => 3.0, :I_1 => 1.0), stop, [:b => b])
    @test abs(ode(stop; idxs = model.S) - exact) > 20 * error
end

@testitem "delays on reactions: what else is in the network" setup = [
    DelayNetworks,
] begin
    using LoweredDistributions: next_generation_matrices

    seir = @reaction_network begin
        @parameters b = 0.35
        @species I(t) = 50.0
        @observables begin
            People ~ S + E + I + R
        end
        b / (S + E + I + R), S + I --> E + I
        waits, E --> I, [delay = $latent]
        waits, I --> R, [delay = $infectious]
    end
    model = lower(seir; name = :flu)
    @test nameof(model) === :flu
    # The default start goes to the first stage, and the default rate stays.
    zeros_for = [:S, :E_1, :E_2, :I_2, :I_3, :R] .=> [950.0, 0, 0, 0, 0, 0]
    sol = solve(ODEProblem(model, zeros_for, (0.0, 40.0)), Tsit5())
    @test sol(0.0; idxs = model.I) == 50
    @test sol(20.0; idxs = model.People) ≈ 1000

    # R from the stages is the rate times the mean time infectious.
    @unpack S, E_1, E_2, I_1, I_2, I_3, R = model
    m = next_generation_matrices(
        model, [E_1, E_2, I_1, I_2, I_3], Dict(S => 1000.0, R => 0.0)
    )
    @test sum(m.F * inv(m.V); dims = 1)[1] ≈ 0.35 * mean(infectious)
end

@testitem "delays on reactions: shares with a delay each" setup = [
    DelayNetworks,
] begin
    using LoweredDistributions: linear_chain_rates

    long = Gamma(2.0, 6.0)
    ward = @reaction_network begin
        @parameters p = 0.2
        @species Ill(t) = 10.0
        waits, Ill --> Died, [delay = $long, share = p]
        waits, Ill --> Well, [delay = $infectious, share = 1 - p]
    end
    model = lower(ward)
    # The default start is split between the first stage of each way out.
    others = filter(x -> name(x) ∉ (:Ill_1, :Ill_3), species(model))
    sol = solve(
        ODEProblem(model, others .=> 0.0, (0.0, 60.0)), Tsit5();
        abstol = 1.0e-10, reltol = 1.0e-10
    )
    for t in (3.0, 10.0, 60.0)
        @test sol(t; idxs = model.Died) ≈ 2 * cdf(long, t) rtol = 1.0e-6
        @test sol(t; idxs = model.Well) ≈ 8 * cdf(infectious, t) rtol = 1.0e-6
    end

    # Newcomers are split on the way in, from a reaction or another delay, and
    # one who stays in a stage while infecting is not split again.
    whole = lower(
        @reaction_network begin
            b, S + I --> E + I
            waits, E --> I, [delay = $latent]
            waits, I --> D, [delay = $long, share = 0.25]
            waits, I --> R, [delay = $infectious, share = 0.75]
        end
    )
    from(x) = filter(r -> any(isequal(x), r.substrates), reactions(whole))
    @test length(from(whole.E_2)) == 2
    @test length(from(whole.S)) == 5
    @test all(r -> length(r.products) == 2, from(whole.S))

    # One delay for every end is the same law however it is written.
    ends(a, b) = lower(
        @reaction_network begin
            waits, I --> D, [delay = $a, share = 0.3]
            waits, I --> R, [delay = $b, share = 0.7]
        end
    )
    together = ends(infectious, infectious)
    apart = ends(infectious, Erlang(3, 1.6))
    @test length(species(together)) == 5
    @test length(species(apart)) == 8
    one = run(together, Dict(:I_1 => 1.0), 9.0)
    other = run(apart, Dict(:I_1 => 0.3, :I_4 => 0.7), 9.0)
    @test one(9.0; idxs = together.D) ≈ other(9.0; idxs = apart.D) rtol = 1.0e-7

    # Two newcomers at once could take different ways.
    @test_throws "2 individuals" lower(
        @reaction_network begin
            b, S --> 2I
            waits, I --> D, [delay = $long, share = 0.3]
            waits, I --> R, [delay = $infectious, share = 0.7]
        end
    )
end

@testitem "delays on reactions: what is not supported says so" setup = [
    DelayNetworks,
] begin
    d, e = latent, infectious
    refuses(text, network) = @test_throws text lower(network)
    refuses(
        "write `waits`", @reaction_network(
            begin
                0.3, E --> I, [delay = $d]
            end
        )
    )
    refuses(
        "write `waits`", @reaction_network(
            begin
                k, E --> I, [delay = $d]
            end
        )
    )
    refuses(
        "one species on the left",
        @reaction_network(
            begin
                waits, E + S --> I, [delay = $d]
            end
        )
    )
    refuses(
        "one species on the left",
        @reaction_network(
            begin
                waits, 2E --> I, [delay = $d]
            end
        )
    )
    refuses(
        "add up to 0.9", @reaction_network begin
            waits, W --> A, [delay = $d, share = 0.3]
            waits, W --> B, [delay = $d, share = 0.6]
        end
    )
    refuses(
        "1 minus the others", @reaction_network begin
            @parameters p q
            waits, W --> A, [delay = $d, share = p]
            waits, W --> B, [delay = $d, share = q]
        end
    )
    refuses(
        "its own `delay_name`", @reaction_network begin
            waits, W --> A, [delay = $d, delay_name = "stay"]
            waits, V --> B, [delay = $e, delay_name = "stay"]
        end
    )
    refuses(
        "write it with `-->`", @reaction_network begin
            m * I, I => 0
            waits, I --> R, [delay = $d]
        end
    )
    refuses(
        "takes two individuals", @reaction_network begin
            k, 2I --> S
            waits, I --> R, [delay = $d]
        end
    )
    refuses(
        "`keep_stage` is for", @reaction_network begin
            v, S --> I, [keep_stage = true]
            waits, I --> R, [delay = $d]
        end
    )
    refuses(
        "this one has equations", @reaction_network begin
            @equations D(V) ~ -V
            waits, I --> R, [delay = $d]
        end
    )
    refuses(
        "this one has events", @reaction_network begin
            @discrete_events (t == 5.0) => [S => S + 1]
            k, S --> I
            waits, I --> R, [delay = $d]
        end
    )
end
