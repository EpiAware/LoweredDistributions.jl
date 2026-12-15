# Internal Documentation

Documentation for `LoweredDistributions`'s internal interface.

## Contents
- [Internal Documentation](internals#Internal-Documentation)
    - [Contents](internals#contents)
    - [Index](internals#index)
    - [Internal API](internals#Internal-API)

## Index
- [`LoweredDistributions._convolve_phase_types`](#LoweredDistributions._convolve_phase_types)
- [`LoweredDistributions._from_moments`](#LoweredDistributions._from_moments)
- [`LoweredDistributions._transient_init`](#LoweredDistributions._transient_init)

## Internal API

LoweredDistributions._convolve_phase_types

```julia
_convolve_phase_types(pts) -> Any

```

```julia
_convolve_phase_types(pts)
```

Fold an iterable of [`PhaseType`](/lib/public#LoweredDistributions.PhaseType)s into the single `PhaseType` of their convolution — the delay of passing through each in turn. Exact rather than fitted: the convolution of phase-types is a phase-type, carrying `sum(length(p.α) for p in pts)` phases.

LoweredDistributions._from_moments

```julia
_from_moments(
    _::Type{F<:Distributions.Distribution},
    m,
    v
) -> Distributions.Exponential

```

```julia
_from_moments(::Type{F}, m, v)
```

Return the member of family `F` with mean `m` and variance `v`.

Closed form for the families whose two moments identify them uniquely.

LoweredDistributions._transient_init

```julia
_transient_init(m::CTMC, transient, _::Type{T}) -> Any

```

```julia
PhaseType(m::CTMC)
```

Read an absorbing [`CTMC`](/lib/public#LoweredDistributions.CTMC) as a canonical [`PhaseType`](/lib/public#LoweredDistributions.PhaseType).

The absorbing state is the one whose generator row is all zero. The remaining states are the transient phases, `S` is the generator restricted to them, and `α` starts in the first transient state — the convention `lower(::Exponential)` already follows.

A chain with no absorbing state, or with more than one, has no scalar time to absorption. That is the shape `lower(::Parallel)` and `lower(::Choose)` produce, and it throws here rather than returning a meaningless law.
