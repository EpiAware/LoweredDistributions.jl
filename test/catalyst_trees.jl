# The course of one individual, written as a tree, as a Catalyst network.

@testsnippet Courses begin
    using LoweredDistributions, ComposedDistributions, Distributions, Catalyst
    using OrdinaryDiffEqTsit5

    latent, dying, healing = Gamma(2.0, 1.5), Gamma(2.0, 6.0), Gamma(3.0, 1.6)
    name(x) = Catalyst.getname(x)
    names_of(xs) = Symbol.(name.(xs))
    # Everything starts at 0 but the species in `start`.
    function at_start(model, start)
        return [s => get(start, name(s), 0) for s in species(model)]
    end
    function run(model, start, stop, values = [])
        u0 = at_start(model, start)
        given = isempty(values) ? u0 : [u0; values]
        prob = ODEProblem(model, given, (0.0, stop))
        return solve(prob, Tsit5(); abstol = 1.0e-10, reltol = 1.0e-10)
    end
    # Infection at rate `b` for each pair, around a course that ends in `over`.
    function outbreak(over, b)
        course = sequential(:ill => latent, :over => over)
        person = lower(course, ReactionSystem; start = :latent)
        infection = @network_component begin
            $b, S + ill --> latent + ill
        end
        return lower(complete(extend(infection, person; name = :outbreak)))
    end
    race = compete(:died => dying, :recovered => healing)
    split = resolve(:died => (dying, 0.2), :recovered => healing)
end

@testitem "a course as a network: what it holds" setup = [Courses] begin
    course = sequential(:ill => latent, :over => split)
    person = lower(course, ReactionSystem)
    @test nameof(person) === :course
    # A species is named after the event that starts it.
    @test names_of(species(person)) == [:birth, :ill, :died, :recovered]
    @test names_of(parameters(person)) == [:waits, :ill_to_died_share]
    ends(r) = only(names_of(r.substrates)) => only(names_of(r.products))
    @test map(ends, reactions(person)) ==
        [:birth => :ill, :ill => :died, :ill => :recovered]
    # Reactions can be added, as it is not complete.
    @test !Catalyst.iscomplete(person)
    named = lower(course, ReactionSystem; start = :latent, name = :flu)
    @test nameof(named) === :flu
    @test first(names_of(species(named))) === :latent

    # A split or a race on its own, and steps within steps.
    @test names_of(species(lower(race, ReactionSystem))) ==
        [:birth, :died, :recovered]
    nested = sequential(
        :ill => latent, :care => sequential(:ward => latent, :home => healing)
    )
    @test names_of(species(lower(nested, ReactionSystem))) ==
        [:birth, :ill, :ward, :home]
end

@testitem "a course as a network: the time to each event" setup = [
    Courses,
] begin
    using ConvolvedDistributions: convolved

    # One in four go to intensive care, then a ward, and the others go home.
    stay, after = Gamma(2.0, 2.0), Exponential(3.0)
    course = sequential(
        :ill => latent, :over => resolve(
            :icu => (sequential(:admitted => stay, :ward => after), 0.25),
            :home => healing
        )
    )
    model = lower(complete(lower(course, ReactionSystem)))
    sol = run(model, Dict(:birth_1 => 1.0), 30.0)
    for t in (2.0, 7.0, 30.0)
        by(steps...) = cdf(convolved(steps...), t)
        ill = cdf(latent, t)
        home, admitted = 0.75 * by(latent, healing), 0.25 * by(latent, stay)
        ward = 0.25 * by(latent, stay, after)
        @test sol(t; idxs = model.home) ≈ home rtol = 1.0e-6
        @test sol(t; idxs = model.ward) ≈ ward rtol = 1.0e-6
        @test sol(t; idxs = model.admitted) ≈ admitted - ward rtol = 1.0e-6
        @test sol(t; idxs = model.ill) ≈ ill - home - admitted rtol = 1.0e-6
    end

    # In a race an outcome that carries on competes with its first step only.
    course = compete(
        :icu => sequential(:admitted => stay, :ward => after), :home => healing
    )
    model = lower(complete(lower(course, ReactionSystem)))
    sol = run(model, Dict(:birth_1 => 1.0), 200.0)
    step = 1.0e-3
    first_to = sum(
        pdf(stay, t) * ccdf(healing, t) * step for t in (step / 2):step:60
    )
    @test sol(200.0; idxs = model.ward) ≈ first_to rtol = 1.0e-5
    @test sol(200.0; idxs = model.home) ≈ 1 - first_to rtol = 1.0e-5
end

@testitem "a course as a network: one person at a time" setup = [
    Courses,
] begin
    using JumpProcesses, Random, Statistics

    # The same outbreak with no stages and no network: every person draws their
    # delays, and the next infection is drawn from who is ill.
    function person_by_person(rng, over, b, people, cases, stop)
        S, now = people - cases, 0.0
        ill, left = Float64[], Tuple{Float64, Symbol}[]
        function infect!(t)
            start = t + rand(rng, latent)
            wait, event = over(rng)
            push!(ill, start)
            return push!(left, (start + wait, event))
        end
        foreach(_ -> infect!(0.0), 1:cases)
        while true
            infectious = count(k -> ill[k] <= now < left[k][1], eachindex(ill))
            changes = filter(>(now), [ill; first.(left)])
            next = minimum(changes; init = Inf)
            rate = b * S * infectious
            at = rate > 0 ? now + randexp(rng) / rate : Inf
            min(next, at) > stop && break
            now = min(next, at)
            at < next && (S -= 1; infect!(at))
        end
        return [S, count(x -> x[1] <= stop && x[2] === :died, left)]
    end
    function first_of(rng)
        death, recovery = rand(rng, dying), rand(rng, healing)
        return min(death, recovery), death < recovery ? :died : :recovered
    end
    one_of(rng) = rand(rng) < 0.2 ? (rand(rng, dying), :died) :
        (rand(rng, healing), :recovered)

    b, stop, runs = 0.35 / 40, 25.0, 4000
    for (tree, draw) in ((race, first_of), (split, one_of))
        model = outbreak(tree, b)
        jumps = JumpProblem(
            model, at_start(model, Dict(:S => 35, :latent_1 => 5)),
            (0.0, stop); save_positions = (false, false)
        )
        network = map(1:runs) do seed
            path = solve(jumps, SSAStepper(); seed)
            return [path(stop; idxs = x) for x in (model.S, model.died)]
        end
        rng = Xoshiro(1)
        people = [
            person_by_person(rng, draw, b, 40, 5, stop) for _ in 1:runs
        ]
        for k in 1:2
            a, c = getindex.(network, k), getindex.(people, k)
            # Four standard errors, which chance passes one time in 16,000.
            error = sqrt((var(a) + var(c)) / runs)
            @test abs(mean(a) - mean(c)) < 4 * error
        end
    end
end

@testitem "a course as a network: the chance is a parameter" setup = [
    Courses,
] begin
    model = outbreak(split, 0.35 / 1000)
    @test :ill_to_died_share in names_of(parameters(model))
    start = Dict(:S => 950.0, :latent_1 => 50.0)
    deaths(model, values = []) =
        run(model, start, 40.0, values)(40.0; idxs = model.died)
    other = resolve(:died => (dying, 0.5), :recovered => healing)
    rebuilt = deaths(outbreak(other, 0.35 / 1000))
    @test deaths(model, [:ill_to_died_share => 0.5]) ≈ rebuilt
    @test !isapprox(deaths(model), rebuilt; rtol = 0.1)

    # Three outcomes have two parameters, and the last is the rest.
    three = resolve(:a => (latent, 0.2), :b => (dying, 0.3), :c => healing)
    network = lower(three, ReactionSystem)
    @test names_of(parameters(network)) ==
        [:waits, :birth_to_a_share, :birth_to_b_share]
    ends = lower(complete(network))
    sol = run(
        ends, Dict(:birth_1 => 0.2, :birth_3 => 0.3, :birth_5 => 0.5), 300.0
    )
    @test [sol(300.0; idxs = x) for x in (ends.a, ends.b, ends.c)] ≈
        [0.2, 0.3, 0.5] rtol = 1.0e-6
end

@testitem "a course as a network: what is not supported says so" setup = [
    Courses,
] begin
    d = latent
    refuses(text, tree) = @test_throws text lower(tree, ReactionSystem)
    both = parallel(:a => d, :b => d)
    refuses("not one path", both)
    refuses("not one path", sequential(:ill => d, :tests => both))
    refuses("inside each outcome", sequential(:over => race, :buried => d))
    refuses("own name", sequential(:ill => d, :again => sequential(:ill => d)))
    refuses("own name", sequential(:ill => d, :birth => d))
    refuses(
        "never happens", resolve(
            :died => (d, 0.2), :never => (ComposedDistributions.NoEvent(), 0.8)
        )
    )
    refuses("one `resolve`", resolve(:over => (race, 0.4), :home => d))
end
