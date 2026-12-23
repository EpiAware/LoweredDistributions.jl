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
