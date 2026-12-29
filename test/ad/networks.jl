# Gradients through a Catalyst network whose delays `lower` turned into stages.
#
# Four groups of people infect each other and move between groups in the middle
# of a delay. `scales` has the scales of the delays as parameters of the
# network, and `rates` sets the rates from the delays.
#
# There is no item for Mooncake in reverse, which cannot follow the parameter
# object of a Catalyst network. The docs say so.

@testmodule Networks begin
    using LoweredDistributions, Catalyst, SciMLBase
    using Catalyst.ModelingToolkitBase: setp_oop
    using DifferentiationInterface: gradient
    using ForwardDiff: ForwardDiff
    using LoweredDistributions: linear_chain_rates
    using LoweredDistributions.Distributions: Erlang, Gamma

    # Rates of [group infected, group of the case], and of [to, from].
    const K = [1.2 0.4 0 0; 0.3 0.9 0 0; 0 0 1.1 0.4; 0 0 0.3 0.9]
    const Q = [0 0 0.01 0; 0 0 0 0.01; 0.02 0 0 0; 0 0.02 0 0]
    const SIZES = Dict(:S1 => 2.0e4, :S2 => 6.0e4, :S3 => 1.0e4, :S4 => 3.0e4)

    function network(latent, infectious)
        t = Catalyst.default_t()
        @parameters b v waits
        group(x) = map(1:4) do g
            name = Symbol(x, g)
            return only(@species $name(t))
        end
        S, E, I, R = map(group, (:S, :E, :I, :R))
        delay(law, delay_name) = [:delay => law, :delay_name => delay_name]
        all_reactions = Reaction[]
        for g in 1:4
            people = S[g] + E[g] + I[g] + R[g]
            for h in 1:4
                K[g, h] > 0 && push!(
                    all_reactions,
                    Reaction(b * K[g, h] / people, [S[g], I[h]], [E[g], I[h]])
                )
                Q[g, h] > 0 && for X in (S, E, I, R)
                    waiting = X === E || X === I
                    metadata = waiting ? [:keep_stage => true] : []
                    push!(
                        all_reactions,
                        Reaction(v * Q[g, h], [X[h]], [X[g]]; metadata)
                    )
                end
            end
            push!(
                all_reactions, Reaction(
                    waits, [E[g]], [I[g]]; metadata = delay(latent, "latent")
                ), Reaction(
                    waits, [I[g]], [R[g]];
                    metadata = delay(infectious, "infectious")
                )
            )
        end
        return lower(
            complete(ReactionSystem(all_reactions, t; name = :groups))
        )
    end

    # The removed after 50 days in steps of a quarter of a day.
    function removed(problem, removed_at, p, ::Type{T}) where {T}
        u = T.(problem.u0)
        du = similar(u)
        for _ in 1:200
            problem.f(du, u, p, 0.0)
            @. u += 0.25 * du
        end
        return sum(u[i] for i in removed_at) / 1000
    end
    function problem_of(model, values)
        start = map(species(model)) do x
            name = Catalyst.getname(x)
            letter = first(string(name))
            return x => get(
                SIZES, name, letter == 'E' ? 5.0 : letter == 'I' ? 4.0 : 0.0
            )
        end
        problem = ODEProblem(model, [start; values], (0.0, 50.0))
        at = findall(
            x -> startswith(string(Catalyst.getname(x)), "R"),
            unknowns(model)
        )
        return problem, at
    end

    @parameters latent infectious
    const SCALES = network(Erlang(2, latent), Erlang(3, infectious))
    const SCALES_PROBLEM, SCALES_AT = problem_of(
        SCALES, [:b => 0.3, :v => 1.0, latent => 1.5, infectious => 1.6]
    )
    const SET_SCALES = setp_oop(
        SCALES_PROBLEM, [SCALES.b, SCALES.v, latent, infectious]
    )
    function scales(x)
        p = SET_SCALES(SCALES_PROBLEM, x)
        return removed(SCALES_PROBLEM, SCALES_AT, p, eltype(x))
    end

    const RATES = network(Gamma(2.0, 1.5), Gamma(3.0, 1.6))
    const RATES_PROBLEM, RATES_AT = problem_of(RATES, [:b => 0.3, :v => 1.0])
    const SET_RATES = setp_oop(
        RATES_PROBLEM, [
            RATES.b, RATES.v, RATES.latent_rate1, RATES.latent_rate2,
            RATES.infectious_rate1, RATES.infectious_rate2,
            RATES.infectious_rate3,
        ]
    )
    function rates(x)
        values = [
            x[1:2]; linear_chain_rates(Gamma(2.0, x[3]), :E, :I);
            linear_chain_rates(Gamma(3.0, x[4]), :I, :R)
        ]
        p = SET_RATES(RATES_PROBLEM, values)
        return removed(RATES_PROBLEM, RATES_AT, p, eltype(x))
    end

    # The same model as loops, with no network.
    function byhand(x)
        a, c = 1 / x[3], 1 / x[4]
        U = zeros(4, 7)
        U[:, 1] .= (2.0e4, 6.0e4, 1.0e4, 3.0e4)
        U[:, 2:3] .= 5.0
        U[:, 4:6] .= 4.0
        for _ in 1:200
            new = [
                x[1] * U[g, 1] / sum(U[g, :]) *
                    sum(K[g, h] * sum(U[h, 4:6]) for h in 1:4) for g in 1:4
            ]
            leave = U .* [0 a a c c c 0]
            dU = hcat(-new, new, leave[:, 2:6]) - leave
            dU += x[2] .* (Q * U .- vec(sum(Q; dims = 1)) .* U)
            U += 0.25 * dU
        end
        return sum(U[:, 7]) / 1000
    end

    const POINTS = ([0.3, 1.0, 1.5, 1.6], [0.4, 0.5, 1.0, 2.5])
    function gradients_are_right(backend)
        return all((scales, rates)) do f
            return all(POINTS) do x
                h = 1.0e-5
                slope = map(1:4) do i
                    step = [j == i ? h : 0.0 for j in 1:4]
                    return (byhand(x + step) - byhand(x - step)) / 2h
                end
                return isapprox(gradient(f, backend, x), slope; rtol = 1.0e-6)
            end
        end
    end
end

@testitem "a network with delays: values" tags = [:ad, :forwarddiff] setup = [
    Networks,
] begin
    for x in Networks.POINTS
        @test Networks.scales(x) ≈ Networks.byhand(x)
        @test Networks.rates(x) ≈ Networks.byhand(x)
    end
end

@testitem "a network with delays: ForwardDiff" tags = [
    :ad, :forwarddiff,
] setup = [Networks] begin
    using ADTypes, ForwardDiff
    @test Networks.gradients_are_right(AutoForwardDiff())
end

@testitem "a network with delays: ReverseDiff" tags = [
    :ad, :reversediff,
] setup = [Networks] begin
    using ADTypes, ReverseDiff
    @test Networks.gradients_are_right(AutoReverseDiff())
end

@testitem "a network with delays: ReverseDiff, compiled" tags = [
    :ad, :reversediff_compiled,
] setup = [Networks] begin
    using ADTypes, ForwardDiff, ReverseDiff
    @test Networks.gradients_are_right(AutoReverseDiff(; compile = true))
    # A tape recorded at one point is right at another.
    recorded, x = Networks.POINTS
    for f in (Networks.scales, Networks.rates)
        tape = ReverseDiff.compile(ReverseDiff.GradientTape(f, recorded))
        @test ReverseDiff.gradient!(zeros(4), tape, x) ≈
            ForwardDiff.gradient(f, x)
    end
end

@testitem "a network with delays: Enzyme forward" tags = [
    :ad, :enzyme, :enzyme_forward,
] setup = [Networks] begin
    using ADTypes, Enzyme
    @test Networks.gradients_are_right(AutoEnzyme(; mode = Enzyme.Forward))
end

@testitem "a network with delays: Enzyme reverse" tags = [
    :ad, :enzyme, :enzyme_reverse,
] setup = [Networks] begin
    using ADTypes, Enzyme
    @test Networks.gradients_are_right(AutoEnzyme(; mode = Enzyme.Reverse))
end

@testitem "a network with delays: Mooncake forward" tags = [
    :ad, :mooncake, :mooncake_forward,
] setup = [Networks] begin
    using ADTypes, Mooncake
    @test Networks.gradients_are_right(AutoMooncakeForward())
end
