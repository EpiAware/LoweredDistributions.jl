# PACKAGE-OWNED — scaffold writes this once and never overwrites it.
#
# Per-backend AD gradient test items. Each backend is its own `@testitem`,
# tagged so the per-backend CI can select it with a tag filter (e.g.
# `julia test/ad/runtests.jl enzyme_reverse`). The harness wiring lives in the
# managed `setup.jl`; the SCENARIOS come from the package's own `ADFixtures`
# registry. This starter seed is generated from `_AD_BACKENDS` (the kit's
# single source of truth for the AD infra) at scaffold time, so it covers
# every backend the kit knows about; add/trim backends and categories to
# match the package afterwards (this file is write-once).

@testitem "ForwardDiff gradients (marginal)" tags = [:ad, :forwarddiff] setup = [ADHelpers] begin
    test_working_backend("ForwardDiff")
end

@testitem "ReverseDiff (tape) gradients (marginal)" tags = [:ad, :reversediff] setup = [ADHelpers] begin
    test_working_backend("ReverseDiff (tape)")
end

@testitem "ReverseDiff (compiled) gradients (marginal)" tags = [:ad, :reversediff_compiled] setup = [ADHelpers] begin
    test_working_backend("ReverseDiff (compiled)")
end

@testitem "Enzyme forward gradients (marginal)" tags = [:ad, :enzyme, :enzyme_forward] setup = [ADHelpers] begin
    test_working_backend("Enzyme forward")
end

@testitem "Enzyme reverse gradients (marginal)" tags = [:ad, :enzyme, :enzyme_reverse] setup = [ADHelpers] begin
    test_working_backend("Enzyme reverse")
end

@testitem "Mooncake reverse gradients (marginal)" tags = [:ad, :mooncake, :mooncake_reverse] setup = [ADHelpers] begin
    test_working_backend("Mooncake reverse")
end

@testitem "Mooncake forward gradients (marginal)" tags = [:ad, :mooncake, :mooncake_forward] setup = [ADHelpers] begin
    test_working_backend("Mooncake forward")
end

# A failed extension precompile only warns when the trigger package loads, and
# the generic AD path still gives the right gradient, so the backends above
# pass without the matrix-exponential rules.
# This item fails on a missing extension.
@testitem "AD rule extensions load" tags = [:ad, :forwarddiff] begin
    using LoweredDistributions
    using EpiAwareADTools
    using ChainRulesCore, ReverseDiff, Mooncake, Enzyme

    @test Base.get_extension(
        LoweredDistributions, :LoweredDistributionsReverseDiffExt
    ) isa Module
    # The matrix exponential rules live in EpiAwareADTools.
    for name in (
            :EpiAwareADToolsChainRulesCoreExt,
            :EpiAwareADToolsReverseDiffExt,
            :EpiAwareADToolsMooncakeExt,
            :EpiAwareADToolsEnzymeExt,
        )
        @test Base.get_extension(EpiAwareADTools, name) isa Module
    end
end

# Add latent (or other) scenario groups as the package needs, e.g.:
# @testitem "ForwardDiff gradients (latent)" tags=[:ad, :forwarddiff]
# setup=[ADHelpers] begin
#     test_working_backend("ForwardDiff"; category = :latent)
# end
