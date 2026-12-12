# Performance over time

How `LoweredDistributions`'s benchmark suites have moved across recent revisions: an overall summary across the package first, then one section per suite.

## Summary

Each benchmark suite's headline timing across recent revisions.

| Suite        | Median ratio | Trend | Status |
|:------------ |:------------:|:-----:|:------:|
| AD gradients |     1.64     |   ↗   | ⚠ reg  |
| Bridges      |     0.57     |   ↘   |   ok   |
| Evaluation   |     0.23     |   ↘   |   ok   |
| Lowering     |     6.39     |   ↗   | ⚠ reg  |
| time_to_load |     1.93     |   ↗   | ⚠ reg  |

_Ratio: latest vs oldest shown revision (1.00 = no change, higher = slower/larger). ⚠ reg = at/above the regression threshold._

_Tables below show the most recent 3 revisions, columns labelled by commit date._

## AD gradients

### Time

| Benchmark                                                                            |       v0.1.0       | 5e99061c104bbe...  | v0.1.0 / 5e99061c104bbe... |
|:------------------------------------------------------------------------------------ |:------------------:|:------------------:|:--------------------------:|
| ctmc(specs...) builder + transition_probability gradient/ForwardDiff                 |    22 ± 7.7 μs     |    21.9 ± 8 μs     |          1 ± 0.51          |
| ctmc(specs...) builder + transition_probability gradient/Mooncake forward            |  0.202 ± 0.017 ms  |  0.202 ± 0.017 ms  |        0.997 ± 0.12        |
| ctmc(specs...) builder + transition_probability gradient/Mooncake reverse            |   1.3 ± 0.082 ms   |  1.36 ± 0.093 ms   |        0.96 ± 0.089        |
| ctmc(specs...) builder + transition_probability gradient/ReverseDiff (tape)          |  0.753 ± 0.18 ms   |   0.77 ± 0.17 ms   |        0.978 ± 0.32        |
| lower(composer) joint-CTMC transition gradient/Enzyme forward                        | 0.0955 ± 0.0065 ms | 0.0932 ± 0.0063 ms |        1.03 ± 0.099        |
| lower(composer) joint-CTMC transition gradient/Enzyme reverse                        |  0.479 ± 0.074 ms  |  0.452 ± 0.081 ms  |        1.06 ± 0.25         |
| lower(composer) joint-CTMC transition gradient/ForwardDiff                           | 0.0451 ± 0.0039 ms | 0.0457 ± 0.0039 ms |        0.988 ± 0.12        |
| lower(composer) joint-CTMC transition gradient/Mooncake forward                      |  0.213 ± 0.02 ms   |  0.219 ± 0.02 ms   |        0.97 ± 0.13         |
| lower(composer) joint-CTMC transition gradient/Mooncake reverse                      |   2.05 ± 0.21 ms   |   2.2 ± 0.26 ms    |        0.932 ± 0.15        |
| lower(composer) joint-CTMC transition gradient/ReverseDiff (tape)                    |   2.59 ± 0.62 ms   |   2.66 ± 0.55 ms   |        0.974 ± 0.31        |
| lower(composer) scalar-composer survival gradient/Enzyme forward                     | 0.0459 ± 0.0032 ms | 0.0482 ± 0.0036 ms |       0.953 ± 0.098        |
| lower(composer) scalar-composer survival gradient/Enzyme reverse                     |  0.671 ± 0.059 ms  |  0.651 ± 0.13 ms   |        1.03 ± 0.23         |
| lower(composer) scalar-composer survival gradient/ForwardDiff                        |   20.9 ± 4.2 μs    |   22.8 ± 4.4 μs    |        0.915 ± 0.26        |
| lower(composer) scalar-composer survival gradient/Mooncake forward                   |  0.101 ± 0.017 ms  |  0.109 ± 0.018 ms  |        0.923 ± 0.22        |
| lower(composer) scalar-composer survival gradient/Mooncake reverse                   |   1.71 ± 0.12 ms   |   1.85 ± 0.13 ms   |       0.922 ± 0.092        |
| lower(composer) scalar-composer survival gradient/ReverseDiff (tape)                 |  0.774 ± 0.19 ms   |  0.796 ± 0.19 ms   |        0.972 ± 0.33        |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Enzyme forward         |   10.5 ± 1.4 μs    |   10.5 ± 1.6 μs    |          1 ± 0.2           |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Enzyme reverse         |  0.324 ± 0.022 ms  |  0.318 ± 0.034 ms  |        1.02 ± 0.13         |
| lower(dist) adaptive Erlang survival gradient (integer shape)/ForwardDiff            |   8.39 ± 0.92 μs   |   8.3 ± 0.78 μs    |        1.01 ± 0.15         |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Mooncake forward       | 0.0386 ± 0.012 ms  | 0.0388 ± 0.013 ms  |        0.993 ± 0.45        |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Mooncake reverse       |  0.509 ± 0.035 ms  |  0.519 ± 0.029 ms  |        0.98 ± 0.087        |
| lower(dist) adaptive Erlang survival gradient (integer shape)/ReverseDiff (tape)     |  0.743 ± 0.18 ms   |  0.756 ± 0.16 ms   |        0.982 ± 0.31        |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Enzyme forward     |   10.3 ± 3.2 μs    |   10.4 ± 3.2 μs    |        0.982 ± 0.43        |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Enzyme reverse     |  0.312 ± 0.04 ms   |   0.3 ± 0.025 ms   |        1.04 ± 0.16         |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/ForwardDiff        |   5.28 ± 0.65 μs   |   5.26 ± 0.65 μs   |          1 ± 0.18          |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Mooncake forward   |   25.3 ± 2.6 μs    |   25.7 ± 3.3 μs    |        0.985 ± 0.16        |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Mooncake reverse   |  0.355 ± 0.035 ms  |  0.381 ± 0.028 ms  |        0.932 ± 0.12        |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/ReverseDiff (tape) |  0.274 ± 0.038 ms  |  0.281 ± 0.044 ms  |        0.973 ± 0.2         |
| lower(dist) adaptive-dispatch survival gradient/Enzyme forward                       |   10.1 ± 2.4 μs    |   9.97 ± 2.7 μs    |        1.01 ± 0.36         |
| lower(dist) adaptive-dispatch survival gradient/Enzyme reverse                       |  0.313 ± 0.025 ms  |   0.3 ± 0.026 ms   |        1.04 ± 0.12         |
| lower(dist) adaptive-dispatch survival gradient/ForwardDiff                          |   5.97 ± 0.96 μs   |   5.73 ± 0.83 μs   |        1.04 ± 0.23         |
| lower(dist) adaptive-dispatch survival gradient/Mooncake forward                     |   26.6 ± 2.2 μs    |    26.6 ± 3 μs     |          1 ± 0.14          |
| lower(dist) adaptive-dispatch survival gradient/Mooncake reverse                     |  0.338 ± 0.039 ms  |  0.361 ± 0.031 ms  |        0.936 ± 0.14        |
| lower(dist) adaptive-dispatch survival gradient/ReverseDiff (tape)                   |  0.318 ± 0.069 ms  |  0.318 ± 0.06 ms   |          1 ± 0.29          |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Enzyme forward                  |   9.94 ± 2.3 μs    |   9.64 ± 1.3 μs    |        1.03 ± 0.28         |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Enzyme reverse                  |  0.309 ± 0.027 ms  |  0.299 ± 0.027 ms  |        1.04 ± 0.13         |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/ForwardDiff                     |   5.76 ± 0.95 μs   |   5.74 ± 0.92 μs   |          1 ± 0.23          |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Mooncake forward                |    26.9 ± 3 μs     |   27.4 ± 3.2 μs    |        0.98 ± 0.16         |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Mooncake reverse                |  0.343 ± 0.038 ms  |  0.354 ± 0.034 ms  |        0.97 ± 0.14         |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/ReverseDiff (tape)              |  0.32 ± 0.059 ms   |  0.327 ± 0.069 ms  |        0.977 ± 0.27        |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Enzyme forward                     |   10.2 ± 1.7 μs    |   10.1 ± 1.8 μs    |          1 ± 0.24          |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Enzyme reverse                     |  0.308 ± 0.02 ms   |  0.299 ± 0.029 ms  |        1.03 ± 0.12         |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/ForwardDiff                        |   8.02 ± 0.6 μs    |   8.08 ± 0.68 μs   |        0.992 ± 0.11        |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Mooncake forward                   | 0.0383 ± 0.013 ms  | 0.0384 ± 0.012 ms  |        0.999 ± 0.46        |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Mooncake reverse                   |  0.486 ± 0.031 ms  |  0.498 ± 0.032 ms  |       0.976 ± 0.088        |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/ReverseDiff (tape)                 |  0.741 ± 0.18 ms   |  0.755 ± 0.16 ms   |        0.983 ± 0.31        |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Enzyme forward          |    27 ± 3.5 μs     |   27.2 ± 3.2 μs    |        0.992 ± 0.17        |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Enzyme reverse          |  0.136 ± 0.011 ms  | 0.122 ± 0.0093 ms  |        1.11 ± 0.12         |
| lower(dist, PhaseType; phases) fixed-count survival gradient/ForwardDiff             |   17.2 ± 2.2 μs    |   17.1 ± 1.2 μs    |          1 ± 0.15          |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Mooncake forward        | 0.063 ± 0.0049 ms  | 0.0636 ± 0.0051 ms |        0.99 ± 0.11         |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Mooncake reverse        |  0.354 ± 0.026 ms  |  0.366 ± 0.028 ms  |        0.965 ± 0.1         |
| lower(dist, PhaseType; phases) fixed-count survival gradient/ReverseDiff (tape)      |   2.69 ± 0.55 ms   |   2.73 ± 0.58 ms   |        0.983 ± 0.29        |
| matrix_exp/transition_probability direct gradient/Enzyme forward                     |    25.8 ± 11 μs    |    26.3 ± 12 μs    |        0.98 ± 0.62         |
| matrix_exp/transition_probability direct gradient/Enzyme reverse                     |  0.313 ± 0.025 ms  |  0.303 ± 0.029 ms  |        1.03 ± 0.13         |
| matrix_exp/transition_probability direct gradient/ForwardDiff                        |   14.4 ± 1.7 μs    |   13.5 ± 1.5 μs    |        1.06 ± 0.17         |
| matrix_exp/transition_probability direct gradient/Mooncake forward                   | 0.0735 ± 0.0068 ms | 0.0738 ± 0.0074 ms |        0.997 ± 0.14        |
| matrix_exp/transition_probability direct gradient/Mooncake reverse                   |  0.473 ± 0.036 ms  |  0.469 ± 0.031 ms  |         1.01 ± 0.1         |
| matrix_exp/transition_probability direct gradient/ReverseDiff (tape)                 |  0.739 ± 0.16 ms   |  0.755 ± 0.16 ms   |        0.979 ± 0.3         |
| ode_problem solve survival gradient (PhaseType)/Enzyme forward                       |   16.6 ± 0.95 ms   |   17.1 ± 0.75 ms   |       0.967 ± 0.069        |
| ode_problem solve survival gradient (PhaseType)/ForwardDiff                          | 0.144 ± 0.0029 ms  |  0.143 ± 0.003 ms  |         1 ± 0.029          |
| ode_problem solve survival gradient (PhaseType)/Mooncake forward                     |   0.122 ± 0.03 s   |  0.121 ± 0.023 s   |        1.01 ± 0.31         |
| ode_problem solve survival gradient (PhaseType, direct)/Enzyme forward               |   16.7 ± 0.8 ms    |   17.2 ± 0.74 ms   |       0.968 ± 0.062        |
| ode_problem solve survival gradient (PhaseType, direct)/ForwardDiff                  | 0.144 ± 0.0031 ms  | 0.143 ± 0.0028 ms  |        1.01 ± 0.03         |
| ode_problem solve survival gradient (PhaseType, direct)/Mooncake forward             |   0.12 ± 0.028 s   |  0.122 ± 0.027 s   |        0.982 ± 0.31        |
| phase_type hyperexponential (α, S) gradient/Enzyme forward                           |   5.81 ± 0.1 μs    |   5.84 ± 0.11 μs   |       0.995 ± 0.026        |
| phase_type hyperexponential (α, S) gradient/Enzyme reverse                           |  1.36 ± 0.054 μs   |   1.37 ± 0.05 μs   |       0.991 ± 0.054        |
| phase_type hyperexponential (α, S) gradient/ForwardDiff                              |  0.506 ± 0.054 μs  |  0.512 ± 0.059 μs  |        0.987 ± 0.15        |
| phase_type hyperexponential (α, S) gradient/Mooncake forward                         |    11 ± 0.71 μs    |   10.9 ± 0.6 μs    |        1.01 ± 0.086        |
| phase_type hyperexponential (α, S) gradient/Mooncake reverse                         |   18.5 ± 0.78 μs   |   19.4 ± 0.8 μs    |       0.955 ± 0.056        |
| phase_type hyperexponential (α, S) gradient/ReverseDiff (tape)                       |   8.12 ± 0.37 μs   |   8.02 ± 0.3 μs    |        1.01 ± 0.059        |
| update(CTMC, rates) transition gradient/Enzyme forward                               |   23.9 ± 9.9 μs    |    24.3 ± 10 μs    |        0.982 ± 0.59        |
| update(CTMC, rates) transition gradient/Enzyme reverse                               |  0.317 ± 0.028 ms  |  0.306 ± 0.027 ms  |        1.03 ± 0.13         |
| update(CTMC, rates) transition gradient/ForwardDiff                                  |    13 ± 1.3 μs     |   13.2 ± 1.7 μs    |        0.985 ± 0.16        |
| update(CTMC, rates) transition gradient/Mooncake forward                             | 0.0731 ± 0.006 ms  | 0.0745 ± 0.0062 ms |        0.982 ± 0.11        |
| update(CTMC, rates) transition gradient/Mooncake reverse                             |  0.497 ± 0.045 ms  |  0.522 ± 0.032 ms  |        0.951 ± 0.1         |
| update(CTMC, rates) transition gradient/ReverseDiff (tape)                           |  0.689 ± 0.16 ms   |  0.693 ± 0.17 ms   |        0.994 ± 0.33        |
| update(Coxian, rates) survival gradient/Enzyme forward                               |   12.7 ± 2.9 μs    |   12.2 ± 2.8 μs    |        1.04 ± 0.34         |
| update(Coxian, rates) survival gradient/Enzyme reverse                               |  0.31 ± 0.022 ms   |  0.302 ± 0.032 ms  |        1.02 ± 0.13         |
| update(Coxian, rates) survival gradient/ForwardDiff                                  |   7.21 ± 1.5 μs    |   7.36 ± 0.76 μs   |        0.979 ± 0.23        |
| update(Coxian, rates) survival gradient/Mooncake forward                             |  0.045 ± 0.013 ms  | 0.0431 ± 0.012 ms  |        1.04 ± 0.42         |
| update(Coxian, rates) survival gradient/Mooncake reverse                             |  0.375 ± 0.043 ms  |  0.381 ± 0.043 ms  |        0.985 ± 0.16        |
| update(Coxian, rates) survival gradient/ReverseDiff (tape)                           |  0.318 ± 0.066 ms  |  0.318 ± 0.06 ms   |          1 ± 0.28          |
| update(ErlangChain, rates) survival gradient/Enzyme forward                          |   10.8 ± 0.94 μs   |    11 ± 1.1 μs     |        0.976 ± 0.13        |
| update(ErlangChain, rates) survival gradient/Enzyme reverse                          |  0.328 ± 0.023 ms  |  0.316 ± 0.028 ms  |        1.04 ± 0.12         |
| update(ErlangChain, rates) survival gradient/ForwardDiff                             |   8.64 ± 0.69 μs   |   8.33 ± 0.61 μs   |        1.04 ± 0.11         |
| update(ErlangChain, rates) survival gradient/Mooncake forward                        | 0.0399 ± 0.012 ms  |  0.046 ± 0.013 ms  |        0.866 ± 0.36        |
| update(ErlangChain, rates) survival gradient/Mooncake reverse                        |  0.537 ± 0.063 ms  |  0.544 ± 0.055 ms  |        0.988 ± 0.15        |
| update(ErlangChain, rates) survival gradient/ReverseDiff (tape)                      |  0.763 ± 0.19 ms   |  0.773 ± 0.16 ms   |        0.988 ± 0.32        |
| update(PhaseType, [α; vec(S)]) survival gradient/Enzyme forward                      |   11.6 ± 2.5 μs    |   11.7 ± 2.5 μs    |        0.994 ± 0.3         |
| update(PhaseType, [α; vec(S)]) survival gradient/Enzyme reverse                      |  0.309 ± 0.034 ms  |  0.296 ± 0.023 ms  |        1.04 ± 0.14         |
| update(PhaseType, [α; vec(S)]) survival gradient/ForwardDiff                         |   6.7 ± 0.82 μs    |   7.04 ± 0.71 μs   |        0.951 ± 0.15        |
| update(PhaseType, [α; vec(S)]) survival gradient/Mooncake forward                    | 0.0418 ± 0.011 ms  |  0.039 ± 0.011 ms  |        1.07 ± 0.41         |
| update(PhaseType, [α; vec(S)]) survival gradient/Mooncake reverse                    |  0.345 ± 0.037 ms  |  0.35 ± 0.026 ms   |        0.988 ± 0.13        |
| update(PhaseType, [α; vec(S)]) survival gradient/ReverseDiff (tape)                  |  0.291 ± 0.047 ms  |  0.293 ± 0.047 ms  |        0.993 ± 0.23        |

### Memory

| Benchmark                                                                            |          v0.1.0           |     5e99061c104bbe...     | v0.1.0 / 5e99061c104bbe... |
|:------------------------------------------------------------------------------------ |:-------------------------:|:-------------------------:|:--------------------------:|
| ctmc(specs...) builder + transition_probability gradient/ForwardDiff                 |  0.22 k allocs: 26.3 kB   |  0.22 k allocs: 26.3 kB   |             1              |
| ctmc(specs...) builder + transition_probability gradient/Mooncake forward            |  2.8 k allocs: 0.123 MB   |  2.8 k allocs: 0.123 MB   |             1              |
| ctmc(specs...) builder + transition_probability gradient/Mooncake reverse            |  8.45 k allocs: 0.79 MB   |  8.45 k allocs: 0.79 MB   |             1              |
| ctmc(specs...) builder + transition_probability gradient/ReverseDiff (tape)          |  8.96 k allocs: 0.371 MB  |  8.96 k allocs: 0.371 MB  |             1              |
| lower(composer) joint-CTMC transition gradient/Enzyme forward                        |  0.8 k allocs: 0.0514 MB  |  0.8 k allocs: 0.0514 MB  |             1              |
| lower(composer) joint-CTMC transition gradient/Enzyme reverse                        |   2 k allocs: 0.196 MB    |   2 k allocs: 0.196 MB    |             1              |
| lower(composer) joint-CTMC transition gradient/ForwardDiff                           | 0.408 k allocs: 0.0391 MB | 0.408 k allocs: 0.0391 MB |             1              |
| lower(composer) joint-CTMC transition gradient/Mooncake forward                      |  1.9 k allocs: 0.119 MB   |  1.9 k allocs: 0.119 MB   |             1              |
| lower(composer) joint-CTMC transition gradient/Mooncake reverse                      |  11.8 k allocs: 1.07 MB   |  11.8 k allocs: 1.07 MB   |             1              |
| lower(composer) joint-CTMC transition gradient/ReverseDiff (tape)                    | 0.0318 M allocs: 1.36 MB  | 0.0318 M allocs: 1.36 MB  |             1              |
| lower(composer) scalar-composer survival gradient/Enzyme forward                     |  0.595 k allocs: 28.8 kB  |  0.595 k allocs: 28.8 kB  |             1              |
| lower(composer) scalar-composer survival gradient/Enzyme reverse                     |  1.47 k allocs: 0.111 MB  |  1.47 k allocs: 0.111 MB  |             1              |
| lower(composer) scalar-composer survival gradient/ForwardDiff                        |  0.305 k allocs: 20.8 kB  |  0.305 k allocs: 20.8 kB  |             1              |
| lower(composer) scalar-composer survival gradient/Mooncake forward                   | 1.44 k allocs: 0.0697 MB  | 1.44 k allocs: 0.0697 MB  |             1              |
| lower(composer) scalar-composer survival gradient/Mooncake reverse                   |  10.9 k allocs: 0.984 MB  |  10.9 k allocs: 0.984 MB  |             1              |
| lower(composer) scalar-composer survival gradient/ReverseDiff (tape)                 |  9.19 k allocs: 0.379 MB  |  9.19 k allocs: 0.379 MB  |             1              |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Enzyme forward         |  0.259 k allocs: 16.7 kB  |  0.259 k allocs: 16.7 kB  |             1              |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Enzyme reverse         | 0.768 k allocs: 0.0801 MB | 0.768 k allocs: 0.0801 MB |             1              |
| lower(dist) adaptive Erlang survival gradient (integer shape)/ForwardDiff            |  0.124 k allocs: 12.5 kB  |  0.124 k allocs: 12.5 kB  |             1              |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Mooncake forward       | 0.586 k allocs: 0.0374 MB | 0.586 k allocs: 0.0374 MB |             1              |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Mooncake reverse       |  3.29 k allocs: 0.58 MB   |  3.29 k allocs: 0.58 MB   |             1              |
| lower(dist) adaptive Erlang survival gradient (integer shape)/ReverseDiff (tape)     |  8.89 k allocs: 0.368 MB  |  8.89 k allocs: 0.368 MB  |             1              |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Enzyme forward     |  0.247 k allocs: 12.7 kB  |  0.247 k allocs: 12.7 kB  |             1              |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Enzyme reverse     | 0.708 k allocs: 0.0726 MB | 0.708 k allocs: 0.0726 MB |             1              |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/ForwardDiff        |  0.118 k allocs: 7.86 kB  |  0.118 k allocs: 7.86 kB  |             1              |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Mooncake forward   |  0.562 k allocs: 30.4 kB  |  0.562 k allocs: 30.4 kB  |             1              |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Mooncake reverse   |  2.73 k allocs: 0.279 MB  |  2.73 k allocs: 0.279 MB  |             1              |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/ReverseDiff (tape) |  3.25 k allocs: 0.137 MB  |  3.25 k allocs: 0.137 MB  |             1              |
| lower(dist) adaptive-dispatch survival gradient/Enzyme forward                       |  0.261 k allocs: 13.7 kB  |  0.261 k allocs: 13.7 kB  |             1              |
| lower(dist) adaptive-dispatch survival gradient/Enzyme reverse                       | 0.647 k allocs: 0.0714 MB | 0.647 k allocs: 0.0714 MB |             1              |
| lower(dist) adaptive-dispatch survival gradient/ForwardDiff                          |  0.125 k allocs: 8.48 kB  |  0.125 k allocs: 8.48 kB  |             1              |
| lower(dist) adaptive-dispatch survival gradient/Mooncake forward                     | 0.588 k allocs: 0.0315 MB | 0.588 k allocs: 0.0315 MB |             1              |
| lower(dist) adaptive-dispatch survival gradient/Mooncake reverse                     |  2.51 k allocs: 0.273 MB  |  2.51 k allocs: 0.273 MB  |             1              |
| lower(dist) adaptive-dispatch survival gradient/ReverseDiff (tape)                   |  3.75 k allocs: 0.154 MB  |  3.75 k allocs: 0.154 MB  |             1              |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Enzyme forward                  |  0.261 k allocs: 13.7 kB  |  0.261 k allocs: 13.7 kB  |             1              |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Enzyme reverse                  | 0.651 k allocs: 0.0715 MB | 0.651 k allocs: 0.0715 MB |             1              |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/ForwardDiff                     |  0.125 k allocs: 8.48 kB  |  0.125 k allocs: 8.48 kB  |             1              |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Mooncake forward                | 0.588 k allocs: 0.0315 MB | 0.588 k allocs: 0.0315 MB |             1              |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Mooncake reverse                |  2.56 k allocs: 0.275 MB  |  2.56 k allocs: 0.275 MB  |             1              |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/ReverseDiff (tape)              |  3.78 k allocs: 0.156 MB  |  3.78 k allocs: 0.156 MB  |             1              |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Enzyme forward                     |  0.245 k allocs: 16.1 kB  |  0.245 k allocs: 16.1 kB  |             1              |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Enzyme reverse                     | 0.631 k allocs: 0.0727 MB | 0.631 k allocs: 0.0727 MB |             1              |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/ForwardDiff                        |  0.117 k allocs: 12.1 kB  |  0.117 k allocs: 12.1 kB  |             1              |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Mooncake forward                   | 0.556 k allocs: 0.0363 MB | 0.556 k allocs: 0.0363 MB |             1              |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Mooncake reverse                   |  3.12 k allocs: 0.571 MB  |  3.12 k allocs: 0.571 MB  |             1              |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/ReverseDiff (tape)                 |  8.87 k allocs: 0.367 MB  |  8.87 k allocs: 0.367 MB  |             1              |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Enzyme forward          |  0.241 k allocs: 28.9 kB  |  0.241 k allocs: 28.9 kB  |             1              |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Enzyme reverse          | 0.621 k allocs: 0.0874 MB | 0.621 k allocs: 0.0874 MB |             1              |
| lower(dist, PhaseType; phases) fixed-count survival gradient/ForwardDiff             |  0.115 k allocs: 25.8 kB  |  0.115 k allocs: 25.8 kB  |             1              |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Mooncake forward        | 0.548 k allocs: 0.0613 MB | 0.548 k allocs: 0.0613 MB |             1              |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Mooncake reverse        |  1.87 k allocs: 0.358 MB  |  1.87 k allocs: 0.358 MB  |             1              |
| lower(dist, PhaseType; phases) fixed-count survival gradient/ReverseDiff (tape)      |  0.033 M allocs: 1.41 MB  |  0.033 M allocs: 1.41 MB  |             1              |
| matrix_exp/transition_probability direct gradient/Enzyme forward                     | 0.496 k allocs: 0.0319 MB | 0.496 k allocs: 0.0319 MB |             1              |
| matrix_exp/transition_probability direct gradient/Enzyme reverse                     | 0.65 k allocs: 0.0721 MB  | 0.65 k allocs: 0.0721 MB  |             1              |
| matrix_exp/transition_probability direct gradient/ForwardDiff                        |  0.123 k allocs: 21.7 kB  |  0.123 k allocs: 21.7 kB  |             1              |
| matrix_exp/transition_probability direct gradient/Mooncake forward                   | 1.05 k allocs: 0.0694 MB  | 1.05 k allocs: 0.0694 MB  |             1              |
| matrix_exp/transition_probability direct gradient/Mooncake reverse                   |  2.99 k allocs: 0.563 MB  |  2.99 k allocs: 0.563 MB  |             1              |
| matrix_exp/transition_probability direct gradient/ReverseDiff (tape)                 |  8.86 k allocs: 0.367 MB  |  8.86 k allocs: 0.367 MB  |             1              |
| ode_problem solve survival gradient (PhaseType)/Enzyme forward                       |  0.0543 M allocs: 2.3 MB  |  0.0543 M allocs: 2.3 MB  |             1              |
| ode_problem solve survival gradient (PhaseType)/ForwardDiff                          |  0.152 k allocs: 7.85 kB  |  0.152 k allocs: 7.85 kB  |             1              |
| ode_problem solve survival gradient (PhaseType)/Mooncake forward                     | 0.883 M allocs: 0.192 GB  | 0.883 M allocs: 0.192 GB  |             1              |
| ode_problem solve survival gradient (PhaseType, direct)/Enzyme forward               |  0.0543 M allocs: 2.3 MB  |  0.0543 M allocs: 2.3 MB  |             1              |
| ode_problem solve survival gradient (PhaseType, direct)/ForwardDiff                  |   0.16 k allocs: 8.2 kB   |   0.16 k allocs: 8.2 kB   |             1              |
| ode_problem solve survival gradient (PhaseType, direct)/Mooncake forward             | 0.883 M allocs: 0.192 GB  | 0.883 M allocs: 0.192 GB  |             1              |
| phase_type hyperexponential (α, S) gradient/Enzyme forward                           |    29  allocs: 1.06 kB    |    29  allocs: 1.06 kB    |             1              |
| phase_type hyperexponential (α, S) gradient/Enzyme reverse                           |   18  allocs: 0.656 kB    |   18  allocs: 0.656 kB    |             1              |
| phase_type hyperexponential (α, S) gradient/ForwardDiff                              |    9  allocs: 0.406 kB    |    9  allocs: 0.406 kB    |             1              |
| phase_type hyperexponential (α, S) gradient/Mooncake forward                         |  0.124 k allocs: 7.08 kB  |  0.124 k allocs: 7.08 kB  |             1              |
| phase_type hyperexponential (α, S) gradient/Mooncake reverse                         |  0.204 k allocs: 10.3 kB  |  0.204 k allocs: 10.3 kB  |             1              |
| phase_type hyperexponential (α, S) gradient/ReverseDiff (tape)                       |  0.123 k allocs: 4.84 kB  |  0.123 k allocs: 4.84 kB  |             1              |
| update(CTMC, rates) transition gradient/Enzyme forward                               |   0.46 k allocs: 31 kB    |   0.46 k allocs: 31 kB    |             1              |
| update(CTMC, rates) transition gradient/Enzyme reverse                               | 0.671 k allocs: 0.0752 MB | 0.671 k allocs: 0.0752 MB |             1              |
| update(CTMC, rates) transition gradient/ForwardDiff                                  |   0.115 k allocs: 20 kB   |   0.115 k allocs: 20 kB   |             1              |
| update(CTMC, rates) transition gradient/Mooncake forward                             | 1.02 k allocs: 0.0671 MB  | 1.02 k allocs: 0.0671 MB  |             1              |
| update(CTMC, rates) transition gradient/Mooncake reverse                             |  3.14 k allocs: 0.48 MB   |  3.14 k allocs: 0.48 MB   |             1              |
| update(CTMC, rates) transition gradient/ReverseDiff (tape)                           |  8.23 k allocs: 0.344 MB  |  8.23 k allocs: 0.344 MB  |             1              |
| update(Coxian, rates) survival gradient/Enzyme forward                               |   0.402 k allocs: 21 kB   |   0.402 k allocs: 21 kB   |             1              |
| update(Coxian, rates) survival gradient/Enzyme reverse                               | 0.702 k allocs: 0.0738 MB | 0.702 k allocs: 0.0738 MB |             1              |
| update(Coxian, rates) survival gradient/ForwardDiff                                  |  0.131 k allocs: 10.6 kB  |  0.131 k allocs: 10.6 kB  |             1              |
| update(Coxian, rates) survival gradient/Mooncake forward                             | 0.87 k allocs: 0.0458 MB  | 0.87 k allocs: 0.0458 MB  |             1              |
| update(Coxian, rates) survival gradient/Mooncake reverse                             |  2.7 k allocs: 0.282 MB   |  2.7 k allocs: 0.282 MB   |             1              |
| update(Coxian, rates) survival gradient/ReverseDiff (tape)                           |  3.68 k allocs: 0.153 MB  |  3.68 k allocs: 0.153 MB  |             1              |
| update(ErlangChain, rates) survival gradient/Enzyme forward                          |  0.263 k allocs: 16.7 kB  |  0.263 k allocs: 16.7 kB  |             1              |
| update(ErlangChain, rates) survival gradient/Enzyme reverse                          | 0.77 k allocs: 0.0824 MB  | 0.77 k allocs: 0.0824 MB  |             1              |
| update(ErlangChain, rates) survival gradient/ForwardDiff                             |  0.126 k allocs: 12.4 kB  |  0.126 k allocs: 12.4 kB  |             1              |
| update(ErlangChain, rates) survival gradient/Mooncake forward                        | 0.594 k allocs: 0.0374 MB | 0.594 k allocs: 0.0374 MB |             1              |
| update(ErlangChain, rates) survival gradient/Mooncake reverse                        |  3.38 k allocs: 0.499 MB  |  3.38 k allocs: 0.499 MB  |             1              |
| update(ErlangChain, rates) survival gradient/ReverseDiff (tape)                      |  9.07 k allocs: 0.376 MB  |  9.07 k allocs: 0.376 MB  |             1              |
| update(PhaseType, [α; vec(S)]) survival gradient/Enzyme forward                      |  0.372 k allocs: 19.6 kB  |  0.372 k allocs: 19.6 kB  |             1              |
| update(PhaseType, [α; vec(S)]) survival gradient/Enzyme reverse                      | 0.633 k allocs: 0.072 MB  | 0.633 k allocs: 0.072 MB  |             1              |
| update(PhaseType, [α; vec(S)]) survival gradient/ForwardDiff                         |  0.121 k allocs: 9.91 kB  |  0.121 k allocs: 9.91 kB  |             1              |
| update(PhaseType, [α; vec(S)]) survival gradient/Mooncake forward                    | 0.812 k allocs: 0.043 MB  | 0.812 k allocs: 0.043 MB  |             1              |
| update(PhaseType, [α; vec(S)]) survival gradient/Mooncake reverse                    |  2.65 k allocs: 0.281 MB  |  2.65 k allocs: 0.281 MB  |             1              |
| update(PhaseType, [α; vec(S)]) survival gradient/ReverseDiff (tape)                  |  3.43 k allocs: 0.144 MB  |  3.43 k allocs: 0.144 MB  |             1              |

## Bridges

### Time

| Benchmark                    |       v0.1.0       | 5e99061c104bbe...  | v0.1.0 / 5e99061c104bbe... |
|:---------------------------- |:------------------:|:------------------:|:--------------------------:|
| jump_problem (JumpProcesses) |   1.7 ± 0.19 μs    |   2.62 ± 0.21 μs   |       0.649 ± 0.091        |
| ode_problem (SciMLBase)      |   19.7 ± 0.38 μs   |   18.6 ± 0.34 μs   |        1.06 ± 0.028        |
| reaction_system (Catalyst)   | 0.0726 ± 0.0022 ms | 0.0754 ± 0.0026 ms |       0.963 ± 0.044        |

### Memory

| Benchmark                    |         v0.1.0          |    5e99061c104bbe...    | v0.1.0 / 5e99061c104bbe... |
|:---------------------------- |:-----------------------:|:-----------------------:|:--------------------------:|
| jump_problem (JumpProcesses) | 0.052 k allocs: 2.38 kB | 0.052 k allocs: 2.38 kB |             1              |
| ode_problem (SciMLBase)      | 0.082 k allocs: 3.41 kB | 0.082 k allocs: 3.41 kB |             1              |
| reaction_system (Catalyst)   | 0.702 k allocs: 26.6 kB | 0.702 k allocs: 26.6 kB |             1              |

## Evaluation

### Time

| Benchmark                             |     v0.1.0     | 5e99061c104bbe... | v0.1.0 / 5e99061c104bbe... |
|:------------------------------------- |:--------------:|:-----------------:|:--------------------------:|
| ctmc builder + transition_probability | 4.96 ± 0.83 μs |  4.95 ± 0.85 μs   |          1 ± 0.24          |
| phase-type matrix_exp                 | 3.71 ± 2.5 μs  |   3.81 ± 2.5 μs   |        0.974 ± 0.91        |

### Memory

| Benchmark                             |         v0.1.0          |    5e99061c104bbe...    | v0.1.0 / 5e99061c104bbe... |
|:------------------------------------- |:-----------------------:|:-----------------------:|:--------------------------:|
| ctmc builder + transition_probability | 0.11 k allocs: 7.69 kB  | 0.11 k allocs: 7.69 kB  |             1              |
| phase-type matrix_exp                 | 0.114 k allocs: 6.22 kB | 0.114 k allocs: 6.22 kB |             1              |

## Lowering

### Time

| Benchmark                      |      v0.1.0       | 5e99061c104bbe... | v0.1.0 / 5e99061c104bbe... |
|:------------------------------ |:-----------------:|:-----------------:|:--------------------------:|
| canonical(Erlang branch)       | 0.165 ± 0.053 μs  | 0.162 ± 0.043 μs  |        1.01 ± 0.42         |
| canonical(PhaseType branch)    | 0.147 ± 0.015 μs  | 0.143 ± 0.014 μs  |        1.03 ± 0.15         |
| canonical(fixed phases)        | 0.232 ± 0.044 μs  | 0.225 ± 0.038 μs  |        1.03 ± 0.26         |
| lower(Exponential)             |  2.12 ± 0.061 μs  |  2.5 ± 0.061 μs   |       0.849 ± 0.032        |
| lower(Gamma, Erlang branch)    | 0.0435 ± 0.025 μs | 0.0441 ± 0.026 μs |        0.985 ± 0.81        |
| lower(Gamma, PhaseType branch) | 0.139 ± 0.072 μs  | 0.149 ± 0.067 μs  |        0.928 ± 0.64        |

### Memory

| Benchmark                      |        v0.1.0        |  5e99061c104bbe...   | v0.1.0 / 5e99061c104bbe... |
|:------------------------------ |:--------------------:|:--------------------:|:--------------------------:|
| canonical(Erlang branch)       | 4  allocs: 0.219 kB  | 4  allocs: 0.219 kB  |             1              |
| canonical(PhaseType branch)    | 4  allocs: 0.188 kB  | 4  allocs: 0.188 kB  |             1              |
| canonical(fixed phases)        | 4  allocs: 0.359 kB  | 4  allocs: 0.359 kB  |             1              |
| lower(Exponential)             | 15  allocs: 0.797 kB | 15  allocs: 0.797 kB |             1              |
| lower(Gamma, Erlang branch)    | 3  allocs: 0.0938 kB | 3  allocs: 0.0938 kB |             1              |
| lower(Gamma, PhaseType branch) | 5  allocs: 0.219 kB  | 5  allocs: 0.219 kB  |             1              |

## time_to_load

### Time

| Benchmark    |      v0.1.0      | 5e99061c104bbe... | v0.1.0 / 5e99061c104bbe... |
|:------------ |:----------------:|:-----------------:|:--------------------------:|
| time_to_load | 0.529 ± 0.0046 s | 0.517 ± 0.0043 s  |        1.02 ± 0.012        |

### Memory

| Benchmark    |         v0.1.0          |    5e99061c104bbe...    | v0.1.0 / 5e99061c104bbe... |
|:------------ |:-----------------------:|:-----------------------:|:--------------------------:|
| time_to_load | 0.149 k allocs: 11.2 kB | 0.149 k allocs: 11.2 kB |             1              |

## Per-benchmark timelines

&lt;details&gt; &lt;summary&gt;Show 6 plots&lt;/summary&gt;

&lt;/details&gt;

## About these benchmarks

`LoweredDistributions` benchmarks its lowering hot paths to track performance over time.

## What the suite covers
- **Lowering**: the adaptive [`lower`](/lib/public#LoweredDistributions.lower) dispatch on both sides of the `c²` split (an `ErlangChain` fit and a `PhaseType` hyperexponential fit), and the type-stable canonical [`lower(dist, PhaseType)`](/lib/public#LoweredDistributions.lower) form, including the AD-stable fixed-phase-count path.

- **Evaluation**: the [`ctmc`](/lib/public#LoweredDistributions.ctmc) builder combined with [`transition_probability`](/lib/public#LoweredDistributions.transition_probability)'s matrix exponential, and the phase-type survival read directly off a canonical `(α, S)` — this package's closest analogue to a `logpdf`-style scoring hot path, since every representation canonicalises to a phase-type before it is scored.

- **Bridges**: turning a lowering into a framework-native problem — Catalyst's `reaction_system`, JumpProcesses' `jump_problem`, and SciMLBase's `ode_problem` — timed as construction only, not simulation.

- **AD gradients**: the same scenarios `test/ad/runtests.jl` exercises, timed per AD backend (ForwardDiff, ReverseDiff, Mooncake, Enzyme). A (scenario, backend) pair is only benchmarked once its gradient is confirmed finite, so a backend that cannot yet handle a scenario is silently omitted rather than failing the run.

## Running the suite locally

```bash
julia --project=benchmark benchmark/run.jl results.json
```

Or compare the working tree against another revision with [AirspeedVelocity](https://github.com/MilesCranmer/AirspeedVelocity.jl)'s `benchpkg`:

```bash
benchpkg --rev=main,dirty --script=benchmark/benchmarks.jl
```

## Framework-specialisation check

The lowering bridges above are framework-agnostic: `reaction_system` builds its Catalyst reactions off the same generic `(α, S)` phase-type walk regardless of which distribution produced it, rather than special-casing an Erlang chain. The block below checks that genericity is not a performance problem, by comparing an Erlang passage time built two ways: a hand-written Catalyst reaction chain (the framework-native form) against [`reaction_system`](/lib/public#LoweredDistributions.reaction_system) applied to [`lower`](/lib/public#LoweredDistributions.lower)'s `ErlangChain` fit of the equivalent `Gamma`. It runs live at docs-build time (a small [Chairmarks](https://github.com/LilithHafner/Chairmarks.jl) budget per point), so the numbers below always reflect the current lowering code, not a pasted snapshot.

```julia
using Catalyst, LoweredDistributions, Distributions, OrdinaryDiffEqTsit5
using Chairmarks

const RATE = 1.0
t = Catalyst.default_t()
Catalyst.@species Src(t) Snk(t)

function native_chain(k)
    species = [(Catalyst.@species $(Symbol(:S, i))(t))[1] for i in 1:k]
    rxs = Reaction[Reaction(RATE, [Src], [species[1]])]
    for i in 1:(k - 1)
        push!(rxs, Reaction(RATE, [species[i]], [species[i + 1]]))
    end
    push!(rxs, Reaction(RATE, [species[k]], [Snk]))
    return ReactionSystem(rxs, t; name = :native)
end

lowered_chain(k) = reaction_system(Gamma(k, 1 / RATE), Src, Snk)

function to_odeprob(rn)
    rn = complete(rn)
    u0 = [s => (isequal(s, Src) ? 1.0 : 0.0) for s in species(rn)]
    return ODEProblem(rn, u0, (0.0, 10.0))
end

for k in (3, 10, 25)
    b_construct_native = @be native_chain($k) seconds=0.5
    b_construct_lowered = @be lowered_chain($k) seconds=0.5
    prob_native = to_odeprob(native_chain(k))
    prob_lowered = to_odeprob(lowered_chain(k))
    b_solve_native = @be solve($prob_native, Tsit5()) seconds=0.5
    b_solve_lowered = @be solve($prob_lowered, Tsit5()) seconds=0.5
    construct_ratio = minimum(b_construct_lowered).time /
                       minimum(b_construct_native).time
    solve_ratio = minimum(b_solve_lowered).time / minimum(b_solve_native).time
    println("k = ", k, ": construction ratio (lowered/native) = ",
        round(construct_ratio; digits = 3), ", solve ratio = ",
        round(solve_ratio; digits = 3))
end
```

```ansi
k = 3: construction ratio (lowered/native) = 0.969, solve ratio = 1.017
k = 10: construction ratio (lowered/native) = 1.003, solve ratio = 0.968
k = 25: construction ratio (lowered/native) = 0.989, solve ratio = 1.01
```

A ratio near 1 means the generic path costs about the same as writing the chain by hand. Construction runs a flat few percent slower — the extra allocations from the generic phase-species-building loop — and does not grow with the phase count; the ODE solve is at parity, since by the time the system reaches the solver both paths have produced the same list of reactions.

## Reading the history

The plot and table below are generated by the `benchmark-history` CI job on every push to `main` and on tagged releases, and published to the repo's `benchmarks` branch. Each point is a full run of the suite above at that revision; a rising line in a timing panel is a regression, a falling one an improvement.
