# Internal Documentation

Documentation for `LoweredDistributions`'s internal interface.

## Contents
- [Internal Documentation](internals#Internal-Documentation)
    - [Contents](internals#contents)
    - [Index](internals#index)
    - [Internal API](internals#Internal-API)

## Index
- [`LoweredDistributions.BranchingCTMC`](#LoweredDistributions.BranchingCTMC)
- [`LoweredDistributions._convolve_phase_types`](#LoweredDistributions._convolve_phase_types)
- [`LoweredDistributions._from_moments`](#LoweredDistributions._from_moments)

## Internal API

LoweredDistributions.BranchingCTMC

```julia
struct BranchingCTMC{C<:CTMC, B<:(AbstractMatrix{<:Real}), S<:(AbstractVector{<:Real})} <: LoweredDistributions.AbstractLowering
```

```julia
BranchingCTMC(chain, births, start)
```

The lowering of a branching process: a [`CTMC`](/lib/public#LoweredDistributions.CTMC) in which individuals start new ones.

An individual moves between the states of `chain`, whose generator is $Q$. While in state $i$ it starts new individuals in state $j$ at the mean rate $B_{ij}$ of `births`. The expected numbers $u$ in the states follow

$$\frac{du}{dt} = (Q + B)^\top u, \qquad u(0) = \text{start}.$$

It is a type of its own because `u` does not sum to one, so nothing that reads a `CTMC` as probabilities can take it.

See also [`ode_problem`](/lib/public#LoweredDistributions.ode_problem).

---

**Fields**
- `chain::CTMC`: The chain each individual moves through.

- `births::AbstractMatrix{<:Real}`: The mean rate at which one in the row's state starts one in the column's.

- `start::AbstractVector{<:Real}`: The expected number in each state at time zero.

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
