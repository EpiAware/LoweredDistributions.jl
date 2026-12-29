# Gradients through a Catalyst network whose delays `lower` turned into stages.
#
# Four groups of people infect each other and move between groups in the middle
# of a delay. `scales` has the scales of the delays as parameters of the
# network, and `rates` sets the rates from the delays. `course` has one group
# whose course is a tree that ends in one of two ways.
#
# `setp_oop` sets the parameters, but for Mooncake in reverse, which fails on
# it. There `SciMLStructures.replace` does, which strict Enzyme does not take.

@testmodule Networks begin
    using LoweredDistributions, Catalyst, SciMLBase
    using ComposedDistributions: resolve, sequential
    using Catalyst.ModelingToolkitBase: SciMLStructures, parameter_index,
        setp_oop
    using .SciMLStructures: Tunable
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

    # The parameters of a problem set in either way, for values of `ps`.
    struct Setter{F}
        set::F
        order::Vector{Int}
    end
    function Setter(problem, ps)
        at = [parameter_index(problem, p).idx for p in ps]
        n = length(first(SciMLStructures.canonicalize(Tunable(), problem.p)))
        order = [only(findall(==(i), at)) for i in 1:n]
        return Setter(setp_oop(problem, ps), order)
    end
    (s::Setter)(problem, x, ::Val{false}) = s.set(problem, x)
    (s::Setter)(problem, x, ::Val{true}) =
        SciMLStructures.replace(Tunable(), problem.p, x[s.order])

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
    const SET_SCALES = Setter(
        SCALES_PROBLEM, [SCALES.b, SCALES.v, latent, infectious]
    )
    function scales(x, replaced = Val(false))
        p = SET_SCALES(SCALES_PROBLEM, x, replaced)
        return removed(SCALES_PROBLEM, SCALES_AT, p, eltype(x))
    end

    const RATES = network(Gamma(2.0, 1.5), Gamma(3.0, 1.6))
    const RATES_PROBLEM, RATES_AT = problem_of(RATES, [:b => 0.3, :v => 1.0])
    const SET_RATES = Setter(
        RATES_PROBLEM, [
            RATES.b, RATES.v, RATES.latent_rate1, RATES.latent_rate2,
            RATES.infectious_rate1, RATES.infectious_rate2,
            RATES.infectious_rate3,
        ]
    )
    function rates(x, replaced = Val(false))
        values = [
            x[1:2]; linear_chain_rates(Gamma(2.0, x[3]), :E, :I);
            linear_chain_rates(Gamma(3.0, x[4]), :I, :R)
        ]
        p = SET_RATES(RATES_PROBLEM, values, replaced)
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

    # One group whose course is a tree. The parameters are the rate of
    # infection, the chance of dying, and the scales of the three delays.
    const COURSE = lower(
        sequential(
            :ill => Gamma(2.0, 1.5),
            :over => resolve(
                :died => (Gamma(2.0, 6.0), 0.2), :recovered => Gamma(3.0, 1.6)
            )
        ), ReactionSystem; start = :latent
    )
    const SPLIT = let
        infection = @network_component begin
            b / 1000, S + ill --> latent + ill
        end
        lower(complete(extend(infection, COURSE; name = :split)))
    end
    const SPLIT_PROBLEM = ODEProblem(
        SPLIT, [
            map(species(SPLIT)) do x
                start = (; S = 950.0, latent_1 = 50.0)
                return x => get(start, Catalyst.getname(x), 0.0)
            end; :b => 0.35
        ], (0.0, 50.0)
    )
    const SPLIT_AT = findall(
        x -> Catalyst.getname(x) in (:died, :recovered), unknowns(SPLIT)
    )
    const SET_SPLIT = Setter(
        SPLIT_PROBLEM, [
            SPLIT.b, SPLIT.ill_to_died_share, SPLIT.latent_to_ill_rate1,
            SPLIT.latent_to_ill_rate2, SPLIT.ill_to_died_rate1,
            SPLIT.ill_to_died_rate2, SPLIT.ill_to_recovered_rate1,
            SPLIT.ill_to_recovered_rate2, SPLIT.ill_to_recovered_rate3,
        ]
    )
    function course(x, replaced = Val(false))
        values = [
            x[1:2]; linear_chain_rates(Gamma(2.0, x[3]), :latent, :ill);
            linear_chain_rates(Gamma(2.0, x[4]), :ill, :died);
            linear_chain_rates(Gamma(3.0, x[5]), :ill, :recovered)
        ]
        p = SET_SPLIT(SPLIT_PROBLEM, values, replaced)
        return removed(SPLIT_PROBLEM, SPLIT_AT, p, eltype(x))
    end
    function course_byhand(x)
        a, c, d = 1 / x[3], 1 / x[4], 1 / x[5]
        S, E1, E2, D1, D2, W1, W2, W3, over = 950.0, 50.0, zeros(7)...
        for _ in 1:200
            new = x[1] / 1000 * S * (D1 + D2 + W1 + W2 + W3)
            S, E1, E2, D1, D2, W1, W2, W3, over = (
                S - new / 4, E1 + (new - a * E1) / 4, E2 + a * (E1 - E2) / 4,
                D1 + (x[2] * a * E2 - c * D1) / 4, D2 + c * (D1 - D2) / 4,
                W1 + ((1 - x[2]) * a * E2 - d * W1) / 4,
                W2 + d * (W1 - W2) / 4, W3 + d * (W2 - W3) / 4,
                over + (c * D2 + d * W3) / 4,
            )
        end
        return over / 1000
    end

    const POINTS = ([0.3, 1.0, 1.5, 1.6], [0.4, 0.5, 1.0, 2.5])
    const COURSE_POINTS =
        ([0.35, 0.2, 1.5, 6.0, 1.6], [0.5, 0.4, 1.0, 4.0, 2.5])
    # Each score, the same as loops, and where to try them.
    const CASES = (
        (scales, byhand, POINTS), (rates, byhand, POINTS),
        (course, course_byhand, COURSE_POINTS),
    )
    replaced(f) = x -> f(x, Val(true))
    function gradients_are_right(backend, by = identity)
        return all(CASES) do (f, by_loops, points)
            return all(points) do x
                h = 1.0e-5
                slope = map(eachindex(x)) do i
                    step = [j == i ? h : 0.0 for j in eachindex(x)]
                    return (by_loops(x + step) - by_loops(x - step)) / 2h
                end
                found = gradient(by(f), backend, x)
                return isapprox(found, slope; rtol = 1.0e-6)
            end
        end
    end
end

@testitem "a network with delays: values" tags = [:ad, :forwarddiff] setup = [
    Networks,
] begin
    for (f, by_loops, points) in Networks.CASES, x in points
        @test f(x) ≈ by_loops(x)
    end
end

@testitem "a network with delays: ForwardDiff" tags = [
    :ad, :forwarddiff,
] setup = [Networks] begin
    using ADTypes, ForwardDiff
    @test Networks.gradients_are_right(AutoForwardDiff())
    @test Networks.gradients_are_right(AutoForwardDiff(), Networks.replaced)
end

@testitem "a network with delays: ReverseDiff" tags = [
    :ad, :reversediff,
] setup = [Networks] begin
    using ADTypes, ReverseDiff
    @test Networks.gradients_are_right(AutoReverseDiff())
    @test Networks.gradients_are_right(AutoReverseDiff(), Networks.replaced)
end

@testitem "a network with delays: ReverseDiff, compiled" tags = [
    :ad, :reversediff_compiled,
] setup = [Networks] begin
    using ADTypes, ForwardDiff, ReverseDiff
    compiled = AutoReverseDiff(; compile = true)
    @test Networks.gradients_are_right(compiled)
    @test Networks.gradients_are_right(compiled, Networks.replaced)
    # A tape recorded at one point is right at another.
    for (f, _, (recorded, x)) in Networks.CASES
        tape = ReverseDiff.compile(ReverseDiff.GradientTape(f, recorded))
        @test ReverseDiff.gradient!(zero(x), tape, x) ≈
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
    @test Networks.gradients_are_right(AutoMooncakeForward(), Networks.replaced)
end

@testitem "a network with delays: Mooncake reverse" tags = [
    :ad, :mooncake, :mooncake_reverse,
] setup = [Networks] begin
    using ADTypes, Mooncake
    @test Networks.gradients_are_right(
        AutoMooncake(; config = nothing), Networks.replaced
    )
end
