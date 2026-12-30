@testitem "the steps that each state is in" begin
    using ComposedDistributions, Distributions
    using LoweredDistributions: state_steps, subgenerator

    # Each step's stages end at a rate of its own, so the rate at which a state
    # is left says which steps it is in.
    rates = (a = 1.0, b = 0.31, c = 0.117, d = 0.043, e = 0.0171, f = 0.0063)
    step(name, stages) = Gamma(stages, 1 / rates[name])
    rate(name) = get(rates, name, 0.0)

    chain = sequential(:a => step(:a, 2), :b => step(:b, 1))
    race = compete(
        :c => step(:c, 2), :late => sequential(
            :d => step(:d, 1), :e => step(:e, 2)
        )
    )
    split = resolve(:c => (step(:c, 2), 0.3), :d => step(:d, 1))
    may_stop = resolve(:c => (step(:c, 2), 0.3), :none => no_event())
    paths = parallel(:first => chain, :f => step(:f, 2))
    trees = (
        chain, race, split, may_stop, paths,
        sequential(:first => chain, :c => step(:c, 1)),
        sequential(:first => chain, :out => race),
        sequential(:out => race, :f => step(:f, 1)),
        sequential(:first => chain, :out => split),
        sequential(:first => chain, :out => may_stop, :f => step(:f, 2)),
        compete(:a => step(:a, 2), :out => may_stop),
        compete(:first => may_stop, :second => may_stop),
        compete(
            :first => sequential(:a => step(:a, 2), :out => may_stop),
            :f => step(:f, 1)
        ),
        compete(
            :first => sequential(:out => may_stop, :a => step(:a, 2)),
            :second => sequential(:late => race, :f => step(:f, 1))
        ),
        parallel(:x => race, :y => split, :f => step(:f, 1)),
        resolve(:x => (paths, 0.4), :d => step(:d, 2)),
        choose(:x => chain, :y => race),
        shared(:tie, chain),
    )
    for tree in trees, chain in (lower(tree), lower(tree, CTMC))
        steps, S = state_steps(tree), subgenerator(chain)
        @test length(steps) == size(S, 1)
        for (i, names) in enumerate(steps)
            @test sum(rate, names; init = 0.0) ≈ -S[i, i]
        end
    end

    # A chain that ends in several times has only the joint chain.
    ends_apart = sequential(:c => step(:c, 1), :after => paths)
    S = subgenerator(lower(ends_apart, CTMC))
    @test map(names -> sum(rate, names), state_steps(ends_apart)) ≈
        [-S[i, i] for i in axes(S, 1)]

    # The names, with the outer step first.
    nested = sequential(
        :ill => step(:a, 2), :ill_late => step(:b, 1), :care => sequential(
            :triage => step(:c, 1), :ward => step(:d, 1)
        )
    )
    @test state_steps(nested) == [
        (:ill,), (:ill,), (:ill_late,), (:care, :triage), (:care, :ward),
    ]
    @test count(names -> :ill in names, state_steps(nested)) == 2
    # A branch that is over is in no step.
    two = parallel(:x => step(:a, 1), :y => step(:b, 1))
    @test state_steps(two) == [(:x, :y), (:x,), (:y,)]
    # Only the first step of a chain is in the race, and the others follow.
    @test state_steps(race) == [
        (:c, :late, :d), (:c, :late, :d), (:late, :e), (:late, :e),
    ]
    @test state_steps(sequential(:out => race))[1] == (:out, :c, :late, :d)

    # No named steps.
    @test state_steps(Gamma(3.0, 1.5)) == [(), (), ()]
    @test state_steps(Exponential(2.0)) == [()]
    @test state_steps(shared(:tie, step(:a, 3))) == [(), (), ()]
    @test eltype(state_steps(Exponential(2.0))) == eltype(state_steps(chain))
end

@testitem "the steps follow the stages that a delay is given" begin
    using ComposedDistributions, Distributions, ForwardDiff
    using LoweredDistributions: state_steps, subgenerator

    tree(s) = sequential(:ill => LogNormal(1.0, s), :care => Exponential(3.0))
    for s in (0.3, 0.45, 0.7, 1.2)
        steps = state_steps(tree(s))
        @test length(steps) == size(subgenerator(lower(tree(s))), 1)
        @test last(steps) == (:care,)
        @test all(==((:ill,)), steps[1:(end - 1)])
    end
    # They hold no numbers, so nothing of them is differentiated.
    seen = Any[]
    ForwardDiff.derivative(0.45) do s
        push!(seen, state_steps(tree(s)))
        return s
    end
    @test only(seen) == state_steps(tree(0.45))

    unknown = sequential(
        :ill => uncertain(Gamma(2.0, 1.0); alpha = LogNormal(0.7, 0.2))
    )
    @test_throws "Uncertain" state_steps(unknown)
end
