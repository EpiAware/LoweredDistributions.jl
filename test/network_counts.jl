# The expected new entries into each species of a network by day.

@testsnippet NetworkCounts begin
    using LoweredDistributions, ComposedDistributions, Distributions
    using ComposableRecurrences, CensoredDistributions, Catalyst
    using ConvolvedDistributions: convolved
    using OrdinaryDiffEqTsit5
    using LoweredDistributions: Expectation

    latent, infectious = Gamma(2.0, 1.5), Gamma(3.0, 1.6)
    name(x) = Symbol(Catalyst.getname(x))
    # The solution of the stages, with `cases` who enter `into` over the first
    # step, as the counts have them.
    function by_stages(network, into, cases, width, start, stop, values)
        t = Catalyst.default_t()
        x = only(filter(x -> name(x) === into, species(network)))
        arrive = Reaction((t < width) * (cases / width), nothing, [x])
        model = lower(
            complete(
                ReactionSystem([reactions(network); arrive], t; name = :seeded)
            )
        )
        u0 = [s => get(start, name(s), 0.0) for s in species(model)]
        problem = ODEProblem(model, [u0; values], (0.0, stop))
        solution = solve(
            problem, Tsit5();
            abstol = 1.0e-9, reltol = 1.0e-9, tstops = [width]
        )
        return entered -> solution(stop; idxs = getproperty(model, entered))
    end
end

@testitem "network counts: they close in on the ODE" setup = [
    NetworkCounts,
] begin
    # A race out of `I`, and then a split out of `H`.
    network = @reaction_network begin
        b, S + I --> E + I
        waits, E --> I, [delay = $latent]
        waits, I --> H, [delay = $(Gamma(2.0, 6.0))]
        waits, I --> R, [delay = $infectious]
        waits, H --> D, [delay = $(Gamma(2.0, 3.0)), share = 0.4]
        waits, H --> Home, [delay = $(Gamma(3.0, 3.0)), share = 0.6]
    end
    ends, b, stop = (:R, :D, :Home), 9.5e-5, 30.0
    gap(width) = begin
        daily = lower(
            network, Expectation; values = [:S => 4990, :b => b],
            max_delay = 90, width
        )
        @test keys(daily) == (:E, :I, :H, :D, :Home, :R)
        steps = round(Int, stop / width)
        new = daily.E(1.0; history = [10.0], stop = steps - 1)
        ode = by_stages(
            network, :E, 10.0, width, Dict(:S => 4990.0), stop, [:b => b]
        )
        infected = abs(sum(new) / (4990 - ode(:S)) - 1)
        return [
            infected;
            [abs(sum(daily[x]([10.0; new])) / ode(x) - 1) for x in ends]
        ]
    end
    gaps = map(gap, (1.0, 0.5, 0.25))
    @test maximum(gaps[1]) < 0.015
    @test maximum(gaps[3]) < 0.002
    # Each halving of the step more than halves the gap.
    @test all(gaps[2] .< gaps[1] ./ 2)
    @test all(gaps[3] .< gaps[2] ./ 2)
end

@testitem "network counts: R and the time to each species" setup = [
    NetworkCounts,
] begin
    # Two people infected by each case, and half the usual contact, keep the
    # numbers level, whatever the delays and the step.
    level(network, stay, width) = lower(
        network, Expectation;
        values = (; S = 1.0e12, b = 2.0e-12 / stay), max_delay = 120, width
    ).E(0.5; history = ones(round(Int, 121 / width)), stop = 5)
    long = Gamma(2.0, 6.0)
    race = @reaction_network begin
        b, S + I --> E + I
        waits, E --> I, [delay = $latent]
        waits, I --> D, [delay = $long]
        waits, I --> R, [delay = $infectious]
    end
    first_of = sum(5.0e-4:1.0e-3:90) do t
        return ccdf(long, t) * ccdf(infectious, t)
    end
    share = @reaction_network begin
        b, S + I --> E + I
        waits, E --> I, [delay = $latent]
        waits, I --> D, [delay = $long, share = 0.3]
        waits, I --> R, [delay = $(LogNormal(1.2, 0.6)), share = 0.7]
    end
    drawn = 0.3 * mean(long) + 0.7 * mean(LogNormal(1.2, 0.6))
    # Infectious at once, for a time with most weight near zero.
    direct = @reaction_network begin
        b, S + I --> 2I
        waits, I --> R, [delay = $(Gamma(0.7, 5.0))]
    end
    narrow = @reaction_network begin
        b, S + I --> E + I
        waits, E --> I, [delay = $(Gamma(40.0, 0.01))]
        waits, I --> R, [delay = $(Gamma(100.0, 0.02))]
    end
    for width in (1, 0.5, 7)
        @test level(race, first_of / 1000, width) ≈ ones(5) rtol = 1.0e-4
        @test level(share, drawn, width) ≈ ones(5) rtol = 1.0e-3
        @test level(narrow, 2.0, width) ≈ ones(5) rtol = 1.0e-6
    end

    # The entries of one person into each species are the masses of the delays.
    daily = lower(
        race, Expectation; values = (; S = 100, b = 0.0), max_delay = 120
    )
    one = [1.0; zeros(120)]
    into_I = daily.I(one)
    @test into_I[1:9] ≈ ComposableRecurrences.delay_masses(latent, 9)
    chance = sum(
        pdf(long, t) * ccdf(infectious, t) * 1.0e-3 for t in 5.0e-4:1.0e-3:120
    )
    @test sum(daily.D(one)) ≈ chance rtol = 1.0e-5
    @test sum(daily.R(one)) ≈ 1 - chance rtol = 1.0e-5
end

@testitem "network counts: contact over time, and plain rates" setup = [
    NetworkCounts,
] begin
    # Leaving at a rate is the same as an exponential delay.
    rates = @reaction_network begin
        b, S + I --> E + I
        σ, E --> I
        γ, I --> R
    end
    delays = @reaction_network begin
        b, S + I --> E + I
        waits, E --> I, [delay = $(Exponential(2.0))]
        waits, I --> R, [delay = $(Exponential(5.0))]
    end
    pool = (; S = 990.0, b = 4.0e-4)
    contact = [15 <= day < 30 ? 0.4 : 1.0 for day in 2:40]
    by_rate = lower(
        rates, Expectation; values = (; pool..., σ = 0.5, γ = 0.2),
        max_delay = 60
    )
    by_delay = lower(delays, Expectation; values = pool, max_delay = 60)
    new = by_rate.E(contact; history = [10.0])
    @test new ≈ by_delay.E(contact; history = [10.0])
    @test sum(new) < sum(by_rate.E(1.0; history = [10.0], stop = 39))

    # The scale of a delay, and a share, as parameters.
    @parameters θ p
    fitted = @reaction_network begin
        b, S + I --> E + I
        waits, E --> I, [delay = $(Erlang(2, θ))]
        waits, I --> D, [delay = $(Exponential(4.0)), share = $p]
        waits, I --> R, [delay = $infectious, share = 1 - $p]
    end
    fixed = @reaction_network begin
        b, S + I --> E + I
        waits, E --> I, [delay = $latent]
        waits, I --> D, [delay = $(Exponential(4.0)), share = 0.3]
        waits, I --> R, [delay = $infectious, share = 0.7]
    end
    # Without values it is read once and can then take any.
    read = lower(fitted, Expectation; max_delay = 60)
    a = @inferred read((; pool..., θ = 1.5, p = 0.3))
    c = lower(fixed, Expectation; values = pool, max_delay = 60)
    @test keys(a) == keys(c)
    @test a.E(1.0; history = [5.0], stop = 30) ≈
        c.E(1.0; history = [5.0], stop = 30)
    @test a.D(ones(30)) ≈ c.D(ones(30))
end

@testitem "network counts: groups" setup = [NetworkCounts] begin
    # Rates of infection of [group infected, group of the case].
    r = [2.4 0.48; 0.48 1.5]
    network = @reaction_network begin
        $(r[1, 1]) * b / 200, S_child + I_child --> E_child + I_child
        $(r[1, 2]) * b / 200, S_child + I_adult --> E_child + I_adult
        $(r[2, 1]) * b / 600, S_adult + I_child --> E_adult + I_child
        $(r[2, 2]) * b / 600, S_adult + I_adult --> E_adult + I_adult
        waits, E_child --> I_child, [delay = $latent]
        waits, E_adult --> I_adult, [delay = $(Gamma(2.0, 1.0))]
        waits, I_child --> R_child, [delay = $(Gamma(3.0, 1.0))]
        waits, I_adult --> R_adult, [delay = $infectious]
    end
    pools, b, stop = (; S_child = 200.0, S_adult = 590.0), 0.15, 40.0
    gaps = map((1.0, 0.5, 0.25)) do width
        daily = lower(
            network, Expectation; values = (; pools..., b), max_delay = 40,
            width
        )
        # One operator for a species, with a row for each group.
        @test keys(daily) == (:E, :I, :R)
        steps = round(Int, stop / width)
        first_cases = [0.0; 10.0;;]
        new = daily.E(1.0; history = first_cases, stop = steps - 1)
        over = daily.R([first_cases new])
        ode = by_stages(
            network, :E_adult, 10.0, width,
            Dict(:S_child => 200.0, :S_adult => 590.0), stop, [:b => b]
        )
        counts = [vec(sum(new; dims = 2)); vec(sum(over; dims = 2))]
        solved = [
            200 - ode(:S_child), 590 - ode(:S_adult), ode(:R_child),
            ode(:R_adult),
        ]
        return maximum(abs.(counts ./ solved .- 1))
    end
    @test gaps[1] < 0.03
    @test gaps[3] < 0.004
    @test gaps[2] < gaps[1] / 2 && gaps[3] < gaps[2] / 2
end

@testitem "network counts: several infectious species" setup = [
    NetworkCounts,
] begin
    # Half as infectious before symptoms as after.
    network = @reaction_network begin
        0.5 * b, S + P --> E + P
        b, S + I --> E + I
        waits, E --> P, [delay = $latent]
        waits, P --> I, [delay = $(Gamma(2.0, 1.0))]
        waits, I --> R, [delay = $infectious]
    end
    daily = lower(
        network, Expectation; max_delay = 60,
        values = (; S = 1.0e12, b = 2.0e-12 / (0.5 * 2.0 + 4.8))
    )
    @test daily.E(0.5; history = ones(61), stop = 4) ≈ ones(4) rtol = 1.0e-4

    # Between groups, one has to be as much more infectious for everyone.
    groups(k) = @reaction_network begin
        0.5 * b, S1 + P1 --> E1 + P1
        b, S1 + I1 --> E1 + I1
        $k * b, S2 + P1 --> E2 + P1
        2 * b, S2 + I1 --> E2 + I1
        b, S1 + I2 --> E1 + I2
        waits, E1 --> P1, [delay = $latent]
        waits, P1 --> I1, [delay = $latent]
        waits, I1 --> R1, [delay = $infectious]
        waits, E2 --> P2, [delay = $latent]
        waits, P2 --> I2, [delay = $latent]
        waits, I2 --> R2, [delay = $infectious]
    end
    values = (; S1 = 100, S2 = 100, b = 1.0e-3)
    even = lower(groups(1.0), Expectation; values, max_delay = 60)
    @test keys(even) == (:E, :P, :I, :R)
    @test_throws "as much more infectious" lower(
        groups(0.1), Expectation; values, max_delay = 60
    )
end

@testitem "network counts: what is not supported says so" setup = [
    NetworkCounts,
] begin
    d, e = latent, infectious
    values = (; S = 100, b = 1.0e-3)
    refuses(text, network; given...) = @test_throws text lower(
        network, Expectation; values, max_delay = 60, given...
    )
    sir = @reaction_network begin
        b, S + I --> 2I
        waits, I --> R, [delay = $e]
    end
    @test lower(sir, Expectation; values, max_delay = 60) isa NamedTuple
    refuses("give a number for b", sir; values = (; S = 100))
    refuses("c in `values` is not", sir; values = (; S = 1, b = 1, c = 2))
    refuses(
        "has to be a number", sir; values = [:S => missing, :b => 1.0e-3]
    )
    refuses("not reached the end", sir; max_delay = 4)
    @test lower(sir, Expectation; values, max_delay = 4, cutoff = nothing) isa
        NamedTuple
    refuses("needs one", sir; max_delay = nothing, cutoff = nothing)
    refuses(
        "depends on time", @reaction_network(
            begin
                ifelse(t > 3, b, 2b), S + I --> 2I
                waits, I --> R, [delay = $e]
            end
        )
    )
    refuses(
        "how many are in", @reaction_network(
            begin
                b / (S + I + R), S + I --> 2I
                waits, I --> R, [delay = $e]
            end
        )
    )
    refuses(
        "changes S other than", @reaction_network(
            begin
                b, S + I --> 2I
                waits, I --> R, [delay = $e]
                0.1, S --> V
            end
        )
    )
    refuses(
        "changes S other than", @reaction_network(
            begin
                b, S + I --> 2I
                waits, I --> S, [delay = $e]
            end
        )
    )
    refuses(
        "come back to", @reaction_network(
            begin
                b, S + I --> E + I
                waits, E --> I, [delay = $d]
                waits, I --> E, [delay = $e]
            end
        )
    )
    refuses(
        "nobody leaves I", @reaction_network(
            begin
                b, S + I --> 2I
            end
        )
    )
    refuses(
        "no reaction infects", @reaction_network(
            begin
                waits, E --> I, [delay = $d]
            end
        )
    )
    refuses(
        "not one person moving on", @reaction_network(
            begin
                b, S + I --> 2I
                waits, I --> R, [delay = $e]
                0.3, 0 --> I
            end
        )
    )
    refuses(
        "or none", @reaction_network(
            begin
                b, S + I --> 2I
                waits, I --> R, [delay = $e, share = 1.0]
                waits, I --> D, [delay = $d]
            end
        )
    )
    refuses(
        "start their names the same", @reaction_network(
            begin
                b, S1 + A --> 2A
                b, S2 + B --> 2B
                waits, A --> R, [delay = $e]
                waits, B --> R, [delay = $e]
            end
        ); values = (; S1 = 9, S2 = 9, b = 0.1)
    )
end

@testitem "network counts: the types are known" setup = [NetworkCounts] begin
    @parameters θ
    race = @reaction_network begin
        b, S + I --> E + I
        waits, E --> I, [delay = $(Erlang(2, θ))]
        waits, I --> D, [delay = $(Erlang(3, 2.0))]
        waits, I --> R, [delay = $(LogNormal(1.4, 0.5))]
    end
    groups = @reaction_network begin
        b, S1 + I1 --> E1 + I1
        a, S1 + I2 --> E1 + I2
        a, S2 + I1 --> E2 + I1
        b, S2 + I2 --> E2 + I2
        waits, E1 --> I1, [delay = $(Erlang(2, θ))]
        waits, E2 --> I2, [delay = $(Erlang(2, θ))]
        0.2, I1 --> R1
        0.3, I2 --> R2
    end
    # Enzyme needs to know them.
    by_race = lower(race, Expectation; max_delay = 60)
    @test (@inferred by_race((; S = 990, b = 5.0e-4, θ = 1.5))) isa NamedTuple
    by_group = lower(groups, Expectation; max_delay = 60)
    values = (; S1 = 990, S2 = 500, b = 5.0e-4, a = 1.0e-4, θ = 1.5)
    @test (@inferred by_group(values)) isa NamedTuple
end

@testitem "network counts: the packages the message names are enough" begin
    # In a new process, as the packages are all loaded in this one. It loads
    # what the message says to and nothing else. Of the packages that the
    # extension waits for, the message leaves out ConvolvedDistributions, as it
    # loads with the others.
    code = raw"""
    using LoweredDistributions, Catalyst
    using LoweredDistributions: Expectation
    using LoweredDistributions.Distributions: Gamma

    network = @reaction_network begin
        b, S + I --> E + I
        waits, E --> I, [delay = $(Gamma(2.0, 1.5))]
        waits, I --> R, [delay = $(Gamma(3.0, 1.6))]
    end
    counts() = lower(
        network, Expectation; values = [:S => 990, :b => 5.0e-4], max_delay = 60
    ).E(1.0; history = [5.0], stop = 5)
    message = try
        counts()
        ""
    catch e
        sprint(showerror, e)
    end
    eval(Meta.parse(match(r"`(using [^`]*)`", message)[1]))
    print(length(counts()))
    """
    command = `$(Base.julia_cmd()) --startup-file=no
        --project=$(Base.active_project()) -e $code`
    @test readchomp(command) == "5"
end
