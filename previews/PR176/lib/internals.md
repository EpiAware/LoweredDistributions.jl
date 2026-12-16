# Internal Documentation

Documentation for `LoweredDistributions`'s internal interface.

## Contents
- [Internal Documentation](internals#Internal-Documentation)
    - [Contents](internals#contents)
    - [Index](internals#index)
    - [Internal API](internals#Internal-API)

## Index
- [`LoweredDistributions._convolve_phase_types`](#LoweredDistributions._convolve_phase_types)

## Internal API

LoweredDistributions._convolve_phase_types

```julia
_convolve_phase_types(pts) -> Any

```

```julia
_convolve_phase_types(pts)
```

Fold an iterable of [`PhaseType`](/lib/public#LoweredDistributions.PhaseType)s into the single `PhaseType` of their convolution — the delay of passing through each in turn. Exact rather than fitted: the convolution of phase-types is a phase-type, carrying `sum(length(p.α) for p in pts)` phases.
