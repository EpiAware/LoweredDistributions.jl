# Performance over time

How `LoweredDistributions`'s benchmark suites have moved across recent revisions: an overall summary across the package first, then one section per suite.

## Summary

Each benchmark suite's headline timing across recent revisions.

| Suite        | Median ratio | Trend | Status |
|:------------ |:------------:|:-----:|:------:|
| AD gradients |     4.99     |   ↗   | ⚠ reg  |
| Bridges      |     0.97     |   ↘   |   ok   |
| Evaluation   |     0.43     |   ↘   |   ok   |
| Lowering     |    11.17     |   ↗   | ⚠ reg  |
| time_to_load |     2.78     |   ↗   | ⚠ reg  |

_Ratio: latest vs oldest shown revision (1.00 = no change, higher = slower/larger). ⚠ reg = at/above the regression threshold._

_Tables below show the most recent 3 revisions, columns labelled by commit date._

## AD gradients

### Time

| Benchmark                                                                            |       v0.1.0       | e8ef68959af0d1...  | v0.1.0 / e8ef68959af0d1... |
|:------------------------------------------------------------------------------------ |:------------------:|:------------------:|:--------------------------:|
| ctmc(specs...) builder + transition_probability gradient/Enzyme forward              |   23.8 ± 6.8 μs    |   15.9 ± 6.7 μs    |         1.5 ± 0.77         |
| ctmc(specs...) builder + transition_probability gradient/Enzyme reverse              | 0.0573 ± 0.012 ms  | 0.0377 ± 0.012 ms  |        1.52 ± 0.57         |
| ctmc(specs...) builder + transition_probability gradient/ForwardDiff                 |    14 ± 5.5 μs     |   9.53 ± 4.7 μs    |        1.47 ± 0.92         |
| ctmc(specs...) builder + transition_probability gradient/Mooncake forward            |  0.229 ± 0.014 ms  |  0.151 ± 0.015 ms  |        1.52 ± 0.18         |
| ctmc(specs...) builder + transition_probability gradient/Mooncake reverse            |  0.525 ± 0.049 ms  |  0.307 ± 0.047 ms  |        1.71 ± 0.31         |
| ctmc(specs...) builder + transition_probability gradient/ReverseDiff (tape)          |  0.0668 ± 0.02 ms  | 0.0633 ± 0.019 ms  |        1.05 ± 0.44         |
| lower(composer) joint-CTMC transition gradient/Enzyme forward                        | 0.0477 ± 0.0062 ms |   29.8 ± 4.9 μs    |         1.6 ± 0.34         |
| lower(composer) joint-CTMC transition gradient/Enzyme reverse                        |  0.168 ± 0.039 ms  |  0.164 ± 0.014 ms  |        1.02 ± 0.25         |
| lower(composer) joint-CTMC transition gradient/ForwardDiff                           |   26.4 ± 7.3 μs    |   20.9 ± 5.8 μs    |        1.26 ± 0.49         |
| lower(composer) joint-CTMC transition gradient/Mooncake forward                      |  0.393 ± 0.021 ms  |  0.274 ± 0.021 ms  |        1.43 ± 0.13         |
| lower(composer) joint-CTMC transition gradient/Mooncake reverse                      |   1.01 ± 0.12 ms   |  0.643 ± 0.074 ms  |        1.57 ± 0.25         |
| lower(composer) scalar-composer survival gradient/Enzyme forward                     |   25.3 ± 3.4 μs    |   9.85 ± 2.6 μs    |        2.57 ± 0.76         |
| lower(composer) scalar-composer survival gradient/Enzyme reverse                     |  0.103 ± 0.011 ms  | 0.0662 ± 0.0067 ms |        1.56 ± 0.23         |
| lower(composer) scalar-composer survival gradient/ForwardDiff                        |    11.8 ± 3 μs     |    6.5 ± 2.8 μs    |        1.82 ± 0.91         |
| lower(composer) scalar-composer survival gradient/Mooncake forward                   |  0.31 ± 0.017 ms   |  0.18 ± 0.015 ms   |        1.72 ± 0.17         |
| lower(composer) scalar-composer survival gradient/Mooncake reverse                   |  0.779 ± 0.081 ms  |  0.373 ± 0.043 ms  |        2.09 ± 0.32         |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Enzyme forward         |    5.5 ± 2.2 μs    |   5.61 ± 2.5 μs    |        0.98 ± 0.58         |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Enzyme reverse         | 0.0348 ± 0.0053 ms | 0.0434 ± 0.0039 ms |        0.801 ± 0.14        |
| lower(dist) adaptive Erlang survival gradient (integer shape)/ForwardDiff            |   3.08 ± 2.6 μs    |   3.27 ± 2.6 μs    |        0.942 ± 1.1         |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Mooncake forward       | 0.0498 ± 0.0094 ms | 0.051 ± 0.0084 ms  |        0.976 ± 0.25        |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Mooncake reverse       |  0.118 ± 0.017 ms  |  0.119 ± 0.016 ms  |        0.989 ± 0.19        |
| lower(dist) adaptive Erlang survival gradient (integer shape)/ReverseDiff (tape)     | 0.0619 ± 0.018 ms  | 0.0624 ± 0.019 ms  |        0.993 ± 0.42        |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Enzyme forward     |   5.51 ± 2.2 μs    |   5.84 ± 2.9 μs    |        0.943 ± 0.59        |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Enzyme reverse     | 0.0376 ± 0.012 ms  | 0.0443 ± 0.0058 ms |        0.849 ± 0.3         |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/ForwardDiff        |   1.88 ± 0.46 μs   |   1.86 ± 0.5 μs    |        1.01 ± 0.37         |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Mooncake forward   | 0.0431 ± 0.0073 ms | 0.0467 ± 0.0085 ms |        0.922 ± 0.23        |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Mooncake reverse   | 0.0935 ± 0.014 ms  | 0.0987 ± 0.014 ms  |        0.947 ± 0.19        |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/ReverseDiff (tape) |    29.9 ± 10 μs    |    28.4 ± 10 μs    |        1.05 ± 0.52         |
| lower(dist) adaptive-dispatch survival gradient/Enzyme forward                       |   6.74 ± 3.6 μs    |   6.53 ± 2.6 μs    |        1.03 ± 0.69         |
| lower(dist) adaptive-dispatch survival gradient/Enzyme reverse                       | 0.038 ± 0.0055 ms  | 0.0437 ± 0.0063 ms |        0.87 ± 0.18         |
| lower(dist) adaptive-dispatch survival gradient/ForwardDiff                          |   1.99 ± 0.54 μs   |   2.21 ± 0.6 μs    |        0.901 ± 0.35        |
| lower(dist) adaptive-dispatch survival gradient/Mooncake forward                     | 0.0365 ± 0.0067 ms |  0.04 ± 0.0066 ms  |        0.914 ± 0.23        |
| lower(dist) adaptive-dispatch survival gradient/Mooncake reverse                     | 0.0816 ± 0.012 ms  |  0.0838 ± 0.01 ms  |        0.974 ± 0.18        |
| lower(dist) adaptive-dispatch survival gradient/ReverseDiff (tape)                   |    30.1 ± 10 μs    |    31.3 ± 12 μs    |         0.96 ± 0.5         |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Enzyme forward                  |   6.34 ± 2.7 μs    |   6.07 ± 2.4 μs    |        1.04 ± 0.61         |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Enzyme reverse                  | 0.0442 ± 0.0094 ms | 0.0407 ± 0.0066 ms |        1.09 ± 0.29         |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/ForwardDiff                     |   2.05 ± 0.6 μs    |   2.08 ± 0.55 μs   |        0.986 ± 0.39        |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Mooncake forward                | 0.0421 ± 0.0085 ms | 0.0434 ± 0.0083 ms |        0.971 ± 0.27        |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Mooncake reverse                | 0.0969 ± 0.015 ms  |  0.084 ± 0.012 ms  |        1.15 ± 0.25         |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/ReverseDiff (tape)              | 0.0368 ± 0.013 ms  | 0.0338 ± 0.012 ms  |        1.09 ± 0.54         |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Enzyme forward                     |   5.13 ± 2.2 μs    |   5.54 ± 2.4 μs    |        0.926 ± 0.56        |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Enzyme reverse                     |   25.8 ± 3.9 μs    | 0.0343 ± 0.0045 ms |        0.754 ± 0.15        |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/ForwardDiff                        |   2.85 ± 2.5 μs    |   3.14 ± 2.8 μs    |        0.907 ± 1.1         |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Mooncake forward                   | 0.0419 ± 0.0077 ms | 0.0476 ± 0.0089 ms |        0.881 ± 0.23        |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Mooncake reverse                   |  0.105 ± 0.045 ms  |  0.124 ± 0.047 ms  |        0.846 ± 0.48        |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/ReverseDiff (tape)                 | 0.0585 ± 0.018 ms  | 0.0621 ± 0.019 ms  |        0.942 ± 0.41        |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Enzyme forward          |   14.7 ± 2.9 μs    |   13.3 ± 2.6 μs    |        1.11 ± 0.31         |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Enzyme reverse          |  0.064 ± 0.01 ms   | 0.0724 ± 0.0077 ms |        0.884 ± 0.17        |
| lower(dist, PhaseType; phases) fixed-count survival gradient/ForwardDiff             |   12.9 ± 6.4 μs    |   12.5 ± 6.7 μs    |        1.03 ± 0.75         |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Mooncake forward        | 0.0633 ± 0.0059 ms | 0.0621 ± 0.0054 ms |        1.02 ± 0.13         |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Mooncake reverse        |  0.165 ± 0.019 ms  |  0.157 ± 0.017 ms  |        1.05 ± 0.17         |
| lower(dist, PhaseType; phases) fixed-count survival gradient/ReverseDiff (tape)      |  0.154 ± 0.032 ms  |  0.139 ± 0.037 ms  |         1.1 ± 0.38         |
| matrix_exp/transition_probability direct gradient/Enzyme forward                     |   15.2 ± 6.7 μs    |   14.9 ± 6.8 μs    |        1.02 ± 0.64         |
| matrix_exp/transition_probability direct gradient/Enzyme reverse                     | 0.0335 ± 0.0037 ms | 0.0388 ± 0.0048 ms |        0.863 ± 0.14        |
| matrix_exp/transition_probability direct gradient/ForwardDiff                        |   8.85 ± 5.3 μs    |   8.96 ± 4.8 μs    |        0.988 ± 0.79        |
| matrix_exp/transition_probability direct gradient/Mooncake forward                   | 0.0639 ± 0.0075 ms | 0.0663 ± 0.0081 ms |        0.963 ± 0.16        |
| matrix_exp/transition_probability direct gradient/Mooncake reverse                   |  0.101 ± 0.017 ms  |  0.104 ± 0.017 ms  |        0.971 ± 0.23        |
| matrix_exp/transition_probability direct gradient/ReverseDiff (tape)                 | 0.0623 ± 0.016 ms  | 0.0624 ± 0.016 ms  |        0.999 ± 0.36        |
| ode_problem solve survival gradient (PhaseType)/ForwardDiff                          | 0.0975 ± 0.0031 ms | 0.0957 ± 0.0046 ms |        1.02 ± 0.058        |
| ode_problem solve survival gradient (PhaseType)/Mooncake forward                     |   0.129 ± 0.03 s   |   0.13 ± 0.032 s   |        0.986 ± 0.34        |
| ode_problem solve survival gradient (PhaseType, direct)/ForwardDiff                  | 0.0895 ± 0.004 ms  | 0.0963 ± 0.0045 ms |        0.929 ± 0.06        |
| ode_problem solve survival gradient (PhaseType, direct)/Mooncake forward             |  0.117 ± 0.025 s   |   0.126 ± 0.03 s   |        0.929 ± 0.29        |
| phase_type hyperexponential (α, S) gradient/Enzyme forward                           |   2.2 ± 0.079 μs   |   2.17 ± 0.12 μs   |        1.01 ± 0.067        |
| phase_type hyperexponential (α, S) gradient/Enzyme reverse                           |  0.601 ± 0.02 μs   |  0.571 ± 0.02 μs   |        1.05 ± 0.051        |
| phase_type hyperexponential (α, S) gradient/ForwardDiff                              |  0.261 ± 0.011 μs  |  0.271 ± 0.011 μs  |       0.963 ± 0.056        |
| phase_type hyperexponential (α, S) gradient/Mooncake forward                         |   9.95 ± 0.75 μs   |   10.7 ± 1.1 μs    |        0.927 ± 0.12        |
| phase_type hyperexponential (α, S) gradient/Mooncake reverse                         |   8.34 ± 0.89 μs   |   8.12 ± 0.83 μs   |        1.03 ± 0.15         |
| phase_type hyperexponential (α, S) gradient/ReverseDiff (tape)                       |   4.56 ± 0.37 μs   |   4.66 ± 0.42 μs   |        0.978 ± 0.12        |
| update(CTMC, rates) transition gradient/Enzyme forward                               |   14.9 ± 7.6 μs    |   15.3 ± 4.5 μs    |        0.976 ± 0.57        |
| update(CTMC, rates) transition gradient/Enzyme reverse                               |    29.8 ± 16 μs    | 0.0518 ± 0.0099 ms |        0.575 ± 0.33        |
| update(CTMC, rates) transition gradient/ForwardDiff                                  |   7.77 ± 4.7 μs    |   7.95 ± 4.5 μs    |        0.977 ± 0.81        |
| update(CTMC, rates) transition gradient/Mooncake forward                             | 0.0676 ± 0.0077 ms | 0.0725 ± 0.0096 ms |        0.932 ± 0.16        |
| update(CTMC, rates) transition gradient/Mooncake reverse                             |  0.109 ± 0.026 ms  |  0.107 ± 0.024 ms  |        1.02 ± 0.33         |
| update(CTMC, rates) transition gradient/ReverseDiff (tape)                           | 0.0589 ± 0.011 ms  | 0.0605 ± 0.011 ms  |        0.974 ± 0.25        |
| update(Coxian, rates) survival gradient/Enzyme forward                               |   6.99 ± 2.4 μs    |    6.7 ± 2.2 μs    |         1.04 ± 0.5         |
| update(Coxian, rates) survival gradient/Enzyme reverse                               |   29.1 ± 7.8 μs    | 0.0465 ± 0.0085 ms |        0.625 ± 0.2         |
| update(Coxian, rates) survival gradient/ForwardDiff                                  |   2.28 ± 0.72 μs   |   2.3 ± 0.88 μs    |        0.992 ± 0.49        |
| update(Coxian, rates) survival gradient/Mooncake forward                             | 0.0482 ± 0.011 ms  | 0.0489 ± 0.0097 ms |        0.986 ± 0.3         |
| update(Coxian, rates) survival gradient/Mooncake reverse                             | 0.0826 ± 0.009 ms  | 0.0862 ± 0.013 ms  |        0.958 ± 0.18        |
| update(Coxian, rates) survival gradient/ReverseDiff (tape)                           |    26.2 ± 12 μs    |    25.5 ± 12 μs    |        1.03 ± 0.66         |
| update(ErlangChain, rates) survival gradient/Enzyme forward                          |   6.31 ± 1.8 μs    |   5.68 ± 1.6 μs    |        1.11 ± 0.44         |
| update(ErlangChain, rates) survival gradient/Enzyme reverse                          | 0.0406 ± 0.0047 ms | 0.0462 ± 0.0038 ms |        0.879 ± 0.12        |
| update(ErlangChain, rates) survival gradient/ForwardDiff                             |   3.44 ± 2.6 μs    |    3.1 ± 2.4 μs    |         1.11 ± 1.2         |
| update(ErlangChain, rates) survival gradient/Mooncake forward                        | 0.0534 ± 0.0097 ms | 0.0513 ± 0.0093 ms |        1.04 ± 0.27         |
| update(ErlangChain, rates) survival gradient/Mooncake reverse                        |  0.12 ± 0.021 ms   |  0.111 ± 0.017 ms  |        1.08 ± 0.25         |
| update(ErlangChain, rates) survival gradient/ReverseDiff (tape)                      | 0.0625 ± 0.016 ms  | 0.0593 ± 0.017 ms  |        1.05 ± 0.41         |
| update(PhaseType, [α; vec(S)]) survival gradient/Enzyme forward                      |   7.19 ± 2.9 μs    |   6.73 ± 2.4 μs    |        1.07 ± 0.57         |
| update(PhaseType, [α; vec(S)]) survival gradient/Enzyme reverse                      | 0.0399 ± 0.0078 ms | 0.0471 ± 0.0092 ms |        0.846 ± 0.23        |
| update(PhaseType, [α; vec(S)]) survival gradient/ForwardDiff                         |   2.21 ± 0.55 μs   |   2.21 ± 0.54 μs   |          1 ± 0.35          |
| update(PhaseType, [α; vec(S)]) survival gradient/Mooncake forward                    |  0.0461 ± 0.01 ms  |  0.0484 ± 0.01 ms  |        0.953 ± 0.29        |
| update(PhaseType, [α; vec(S)]) survival gradient/Mooncake reverse                    | 0.0824 ± 0.014 ms  | 0.0863 ± 0.012 ms  |        0.956 ± 0.21        |
| update(PhaseType, [α; vec(S)]) survival gradient/ReverseDiff (tape)                  |   23.9 ± 9.3 μs    |     25 ± 10 μs     |        0.955 ± 0.54        |
| lower(composer) joint-CTMC transition gradient/ReverseDiff (tape)                    |                    |  0.196 ± 0.029 ms  |                            |
| lower(composer) scalar-composer survival gradient/ReverseDiff (tape)                 |                    | 0.0718 ± 0.018 ms  |                            |

### Memory

| Benchmark                                                                            |          v0.1.0           |     e8ef68959af0d1...     | v0.1.0 / e8ef68959af0d1... |
|:------------------------------------------------------------------------------------ |:-------------------------:|:-------------------------:|:--------------------------:|
| ctmc(specs...) builder + transition_probability gradient/Enzyme forward              | 0.601 k allocs: 0.0358 MB | 0.494 k allocs: 0.0323 MB |            1.11            |
| ctmc(specs...) builder + transition_probability gradient/Enzyme reverse              |  0.6 k allocs: 0.0657 MB  | 0.358 k allocs: 0.0565 MB |            1.16            |
| ctmc(specs...) builder + transition_probability gradient/ForwardDiff                 |  0.22 k allocs: 26.3 kB   |  0.147 k allocs: 22.8 kB  |            1.16            |
| ctmc(specs...) builder + transition_probability gradient/Mooncake forward            |  3.39 k allocs: 0.178 MB  |  2.33 k allocs: 0.119 MB  |            1.49            |
| ctmc(specs...) builder + transition_probability gradient/Mooncake reverse            |  6.71 k allocs: 0.461 MB  |  4.18 k allocs: 0.334 MB  |            1.38            |
| ctmc(specs...) builder + transition_probability gradient/ReverseDiff (tape)          | 2.17 k allocs: 0.0923 MB  | 2.12 k allocs: 0.0905 MB  |            1.02            |
| lower(composer) joint-CTMC transition gradient/Enzyme forward                        | 0.777 k allocs: 0.0507 MB | 0.621 k allocs: 0.0456 MB |            1.11            |
| lower(composer) joint-CTMC transition gradient/Enzyme reverse                        |  1.24 k allocs: 0.145 MB  |  1.01 k allocs: 0.138 MB  |            1.05            |
| lower(composer) joint-CTMC transition gradient/ForwardDiff                           | 0.394 k allocs: 0.0387 MB | 0.338 k allocs: 0.0358 MB |            1.08            |
| lower(composer) joint-CTMC transition gradient/Mooncake forward                      |  3.4 k allocs: 0.206 MB   |  2.42 k allocs: 0.154 MB  |            1.33            |
| lower(composer) joint-CTMC transition gradient/Mooncake reverse                      |   11 k allocs: 0.99 MB    |  6.78 k allocs: 0.777 MB  |            1.27            |
| lower(composer) scalar-composer survival gradient/Enzyme forward                     |  0.576 k allocs: 28.1 kB  |  0.416 k allocs: 22.7 kB  |            1.24            |
| lower(composer) scalar-composer survival gradient/Enzyme reverse                     | 0.913 k allocs: 0.082 MB  | 0.673 k allocs: 0.0738 MB |            1.11            |
| lower(composer) scalar-composer survival gradient/ForwardDiff                        |  0.29 k allocs: 20.2 kB   |   0.23 k allocs: 17 kB    |            1.19            |
| lower(composer) scalar-composer survival gradient/Mooncake forward                   |  2.69 k allocs: 0.142 MB  |  1.7 k allocs: 0.0897 MB  |            1.58            |
| lower(composer) scalar-composer survival gradient/Mooncake reverse                   |  9.03 k allocs: 0.646 MB  |  4.82 k allocs: 0.427 MB  |            1.51            |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Enzyme forward         |  0.25 k allocs: 16.3 kB   |  0.25 k allocs: 16.3 kB   |             1              |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Enzyme reverse         | 0.379 k allocs: 0.0589 MB | 0.379 k allocs: 0.0589 MB |             1              |
| lower(dist) adaptive Erlang survival gradient (integer shape)/ForwardDiff            |  0.125 k allocs: 12.5 kB  |  0.125 k allocs: 12.5 kB  |             1              |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Mooncake forward       | 0.762 k allocs: 0.0466 MB | 0.762 k allocs: 0.0466 MB |             1              |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Mooncake reverse       |  1.5 k allocs: 0.246 MB   |  1.5 k allocs: 0.246 MB   |             1              |
| lower(dist) adaptive Erlang survival gradient (integer shape)/ReverseDiff (tape)     | 2.05 k allocs: 0.0877 MB  | 2.05 k allocs: 0.0877 MB  |             1              |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Enzyme forward     |  0.238 k allocs: 12.4 kB  |  0.238 k allocs: 12.4 kB  |             1              |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Enzyme reverse     | 0.355 k allocs: 0.0537 MB | 0.355 k allocs: 0.0537 MB |             1              |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/ForwardDiff        |  0.119 k allocs: 7.89 kB  |  0.119 k allocs: 7.89 kB  |             1              |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Mooncake forward   | 0.745 k allocs: 0.0392 MB | 0.745 k allocs: 0.0392 MB |             1              |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Mooncake reverse   |  1.48 k allocs: 0.136 MB  |  1.48 k allocs: 0.136 MB  |             1              |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/ReverseDiff (tape) | 1.17 k allocs: 0.0517 MB  | 1.17 k allocs: 0.0517 MB  |             1              |
| lower(dist) adaptive-dispatch survival gradient/Enzyme forward                       |  0.252 k allocs: 13.3 kB  |  0.252 k allocs: 13.3 kB  |             1              |
| lower(dist) adaptive-dispatch survival gradient/Enzyme reverse                       | 0.355 k allocs: 0.0551 MB | 0.355 k allocs: 0.0551 MB |             1              |
| lower(dist) adaptive-dispatch survival gradient/ForwardDiff                          |  0.125 k allocs: 8.48 kB  |  0.125 k allocs: 8.48 kB  |             1              |
| lower(dist) adaptive-dispatch survival gradient/Mooncake forward                     | 0.722 k allocs: 0.0385 MB | 0.722 k allocs: 0.0385 MB |             1              |
| lower(dist) adaptive-dispatch survival gradient/Mooncake reverse                     |  1.24 k allocs: 0.125 MB  |  1.24 k allocs: 0.125 MB  |             1              |
| lower(dist) adaptive-dispatch survival gradient/ReverseDiff (tape)                   | 1.25 k allocs: 0.0554 MB  | 1.25 k allocs: 0.0554 MB  |             1              |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Enzyme forward                  |  0.252 k allocs: 13.3 kB  |  0.252 k allocs: 13.3 kB  |             1              |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Enzyme reverse                  | 0.359 k allocs: 0.0552 MB | 0.359 k allocs: 0.0552 MB |             1              |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/ForwardDiff                     |  0.125 k allocs: 8.48 kB  |  0.125 k allocs: 8.48 kB  |             1              |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Mooncake forward                | 0.733 k allocs: 0.039 MB  | 0.733 k allocs: 0.039 MB  |             1              |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Mooncake reverse                |  1.28 k allocs: 0.127 MB  |  1.28 k allocs: 0.127 MB  |             1              |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/ReverseDiff (tape)              |  1.29 k allocs: 0.057 MB  |  1.29 k allocs: 0.057 MB  |             1              |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Enzyme forward                     |  0.236 k allocs: 15.8 kB  |  0.236 k allocs: 15.8 kB  |             1              |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Enzyme reverse                     | 0.339 k allocs: 0.0564 MB | 0.339 k allocs: 0.0564 MB |             1              |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/ForwardDiff                        |  0.117 k allocs: 12.1 kB  |  0.117 k allocs: 12.1 kB  |             1              |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Mooncake forward                   | 0.71 k allocs: 0.0442 MB  | 0.71 k allocs: 0.0442 MB  |             1              |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Mooncake reverse                   |  1.32 k allocs: 0.237 MB  |  1.32 k allocs: 0.237 MB  |             1              |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/ReverseDiff (tape)                 | 2.03 k allocs: 0.0868 MB  | 2.03 k allocs: 0.0868 MB  |             1              |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Enzyme forward          |  0.232 k allocs: 28.6 kB  |  0.232 k allocs: 28.6 kB  |             1              |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Enzyme reverse          | 0.329 k allocs: 0.0708 MB | 0.329 k allocs: 0.0708 MB |             1              |
| lower(dist, PhaseType; phases) fixed-count survival gradient/ForwardDiff             |  0.115 k allocs: 25.8 kB  |  0.115 k allocs: 25.8 kB  |             1              |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Mooncake forward        | 0.69 k allocs: 0.0686 MB  | 0.69 k allocs: 0.0686 MB  |             1              |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Mooncake reverse        |  1.32 k allocs: 0.309 MB  |  1.32 k allocs: 0.309 MB  |             1              |
| lower(dist, PhaseType; phases) fixed-count survival gradient/ReverseDiff (tape)      |  4.46 k allocs: 0.201 MB  |  4.46 k allocs: 0.201 MB  |             1              |
| matrix_exp/transition_probability direct gradient/Enzyme forward                     | 0.488 k allocs: 0.0316 MB | 0.488 k allocs: 0.0316 MB |             1              |
| matrix_exp/transition_probability direct gradient/Enzyme reverse                     | 0.358 k allocs: 0.056 MB  | 0.358 k allocs: 0.056 MB  |             1              |
| matrix_exp/transition_probability direct gradient/ForwardDiff                        |  0.123 k allocs: 21.7 kB  |  0.123 k allocs: 21.7 kB  |             1              |
| matrix_exp/transition_probability direct gradient/Mooncake forward                   | 1.17 k allocs: 0.0761 MB  | 1.17 k allocs: 0.0761 MB  |             1              |
| matrix_exp/transition_probability direct gradient/Mooncake reverse                   |  1.28 k allocs: 0.234 MB  |  1.28 k allocs: 0.234 MB  |             1              |
| matrix_exp/transition_probability direct gradient/ReverseDiff (tape)                 | 2.06 k allocs: 0.0883 MB  | 2.06 k allocs: 0.0883 MB  |             1              |
| ode_problem solve survival gradient (PhaseType)/ForwardDiff                          |  0.164 k allocs: 8.45 kB  |  0.164 k allocs: 8.45 kB  |             1              |
| ode_problem solve survival gradient (PhaseType)/Mooncake forward                     | 0.978 M allocs: 0.219 GB  | 0.978 M allocs: 0.219 GB  |             1              |
| ode_problem solve survival gradient (PhaseType, direct)/ForwardDiff                  |  0.172 k allocs: 8.79 kB  |  0.172 k allocs: 8.79 kB  |             1              |
| ode_problem solve survival gradient (PhaseType, direct)/Mooncake forward             | 0.978 M allocs: 0.219 GB  | 0.978 M allocs: 0.219 GB  |             1              |
| phase_type hyperexponential (α, S) gradient/Enzyme forward                           |   20  allocs: 0.734 kB    |   20  allocs: 0.734 kB    |             1              |
| phase_type hyperexponential (α, S) gradient/Enzyme reverse                           |   18  allocs: 0.656 kB    |   18  allocs: 0.656 kB    |             1              |
| phase_type hyperexponential (α, S) gradient/ForwardDiff                              |    9  allocs: 0.406 kB    |    9  allocs: 0.406 kB    |             1              |
| phase_type hyperexponential (α, S) gradient/Mooncake forward                         |  0.144 k allocs: 8.03 kB  |  0.144 k allocs: 8.03 kB  |             1              |
| phase_type hyperexponential (α, S) gradient/Mooncake reverse                         |  0.195 k allocs: 9.9 kB   |  0.195 k allocs: 9.9 kB   |             1              |
| phase_type hyperexponential (α, S) gradient/ReverseDiff (tape)                       |  0.148 k allocs: 5.62 kB  |  0.148 k allocs: 5.62 kB  |             1              |
| update(CTMC, rates) transition gradient/Enzyme forward                               |  0.452 k allocs: 30.7 kB  |  0.452 k allocs: 30.7 kB  |             1              |
| update(CTMC, rates) transition gradient/Enzyme reverse                               | 0.332 k allocs: 0.0569 MB | 0.332 k allocs: 0.0569 MB |             1              |
| update(CTMC, rates) transition gradient/ForwardDiff                                  |   0.115 k allocs: 20 kB   |   0.115 k allocs: 20 kB   |             1              |
| update(CTMC, rates) transition gradient/Mooncake forward                             | 1.17 k allocs: 0.0751 MB  | 1.17 k allocs: 0.0751 MB  |             1              |
| update(CTMC, rates) transition gradient/Mooncake reverse                             |  1.42 k allocs: 0.151 MB  |  1.42 k allocs: 0.151 MB  |             1              |
| update(CTMC, rates) transition gradient/ReverseDiff (tape)                           | 1.88 k allocs: 0.0812 MB  | 1.88 k allocs: 0.0812 MB  |             1              |
| update(Coxian, rates) survival gradient/Enzyme forward                               |  0.394 k allocs: 20.7 kB  |  0.394 k allocs: 20.7 kB  |             1              |
| update(Coxian, rates) survival gradient/Enzyme reverse                               | 0.373 k allocs: 0.0558 MB | 0.373 k allocs: 0.0558 MB |             1              |
| update(Coxian, rates) survival gradient/ForwardDiff                                  |  0.131 k allocs: 10.6 kB  |  0.131 k allocs: 10.6 kB  |             1              |
| update(Coxian, rates) survival gradient/Mooncake forward                             | 1.03 k allocs: 0.0541 MB  | 1.03 k allocs: 0.0541 MB  |             1              |
| update(Coxian, rates) survival gradient/Mooncake reverse                             |  1.43 k allocs: 0.134 MB  |  1.43 k allocs: 0.134 MB  |             1              |
| update(Coxian, rates) survival gradient/ReverseDiff (tape)                           | 1.23 k allocs: 0.0546 MB  | 1.23 k allocs: 0.0546 MB  |             1              |
| update(ErlangChain, rates) survival gradient/Enzyme forward                          |  0.253 k allocs: 16.3 kB  |  0.253 k allocs: 16.3 kB  |             1              |
| update(ErlangChain, rates) survival gradient/Enzyme reverse                          | 0.381 k allocs: 0.0609 MB | 0.381 k allocs: 0.0609 MB |             1              |
| update(ErlangChain, rates) survival gradient/ForwardDiff                             |  0.127 k allocs: 12.5 kB  |  0.127 k allocs: 12.5 kB  |             1              |
| update(ErlangChain, rates) survival gradient/Mooncake forward                        | 0.773 k allocs: 0.0467 MB | 0.773 k allocs: 0.0467 MB |             1              |
| update(ErlangChain, rates) survival gradient/Mooncake reverse                        |  1.54 k allocs: 0.152 MB  |  1.54 k allocs: 0.152 MB  |             1              |
| update(ErlangChain, rates) survival gradient/ReverseDiff (tape)                      | 1.95 k allocs: 0.0844 MB  | 1.95 k allocs: 0.0844 MB  |             1              |
| update(PhaseType, [α; vec(S)]) survival gradient/Enzyme forward                      |  0.364 k allocs: 19.3 kB  |  0.364 k allocs: 19.3 kB  |             1              |
| update(PhaseType, [α; vec(S)]) survival gradient/Enzyme reverse                      | 0.341 k allocs: 0.0555 MB | 0.341 k allocs: 0.0555 MB |             1              |
| update(PhaseType, [α; vec(S)]) survival gradient/ForwardDiff                         |  0.121 k allocs: 9.91 kB  |  0.121 k allocs: 9.91 kB  |             1              |
| update(PhaseType, [α; vec(S)]) survival gradient/Mooncake forward                    | 0.957 k allocs: 0.0506 MB | 0.957 k allocs: 0.0506 MB |             1              |
| update(PhaseType, [α; vec(S)]) survival gradient/Mooncake reverse                    |  1.37 k allocs: 0.132 MB  |  1.37 k allocs: 0.132 MB  |             1              |
| update(PhaseType, [α; vec(S)]) survival gradient/ReverseDiff (tape)                  | 1.11 k allocs: 0.0502 MB  | 1.11 k allocs: 0.0502 MB  |             1              |
| lower(composer) joint-CTMC transition gradient/ReverseDiff (tape)                    |                           |  5.65 k allocs: 0.248 MB  |                            |
| lower(composer) scalar-composer survival gradient/ReverseDiff (tape)                 |                           | 2.32 k allocs: 0.0976 MB  |                            |

## Bridges

### Time

| Benchmark                    |      v0.1.0       | e8ef68959af0d1... | v0.1.0 / e8ef68959af0d1... |
|:---------------------------- |:-----------------:|:-----------------:|:--------------------------:|
| jump_problem (JumpProcesses) |  1.04 ± 0.091 μs  |  1.06 ± 0.14 μs   |        0.981 ± 0.16        |
| ode_problem (SciMLBase)      |  18.8 ± 0.31 μs   |  18.7 ± 0.24 μs   |        1.01 ± 0.021        |
| reaction_system (Catalyst)   | 0.085 ± 0.0052 ms | 0.08 ± 0.0057 ms  |         1.06 ± 0.1         |

### Memory

| Benchmark                    |         v0.1.0          |    e8ef68959af0d1...    | v0.1.0 / e8ef68959af0d1... |
|:---------------------------- |:-----------------------:|:-----------------------:|:--------------------------:|
| jump_problem (JumpProcesses) | 0.053 k allocs: 2.41 kB | 0.055 k allocs: 2.5 kB  |           0.963            |
| ode_problem (SciMLBase)      | 0.083 k allocs: 3.44 kB | 0.083 k allocs: 3.44 kB |             1              |
| reaction_system (Catalyst)   | 0.691 k allocs: 26.2 kB | 0.663 k allocs: 26.1 kB |            1.01            |

## Evaluation

### Time

| Benchmark                             |     v0.1.0     | e8ef68959af0d1... | v0.1.0 / e8ef68959af0d1... |
|:------------------------------------- |:--------------:|:-----------------:|:--------------------------:|
| ctmc builder + transition_probability | 2.44 ± 0.67 μs |  2.33 ± 0.46 μs   |        1.05 ± 0.35         |
| phase-type matrix_exp                 |   2.8 ± 3 μs   |   2.33 ± 3.2 μs   |         1.2 ± 2.1          |

### Memory

| Benchmark                             |         v0.1.0          |    e8ef68959af0d1...    | v0.1.0 / e8ef68959af0d1... |
|:------------------------------------- |:-----------------------:|:-----------------------:|:--------------------------:|
| ctmc builder + transition_probability | 0.11 k allocs: 7.69 kB  | 0.11 k allocs: 7.69 kB  |             1              |
| phase-type matrix_exp                 | 0.114 k allocs: 6.22 kB | 0.114 k allocs: 6.22 kB |             1              |

## Lowering

### Time

| Benchmark                      |      v0.1.0      | e8ef68959af0d1... | v0.1.0 / e8ef68959af0d1... |
|:------------------------------ |:----------------:|:-----------------:|:--------------------------:|
| canonical(Erlang branch)       | 0.095 ± 0.004 μs | 0.094 ± 0.003 μs  |        1.01 ± 0.053        |
| canonical(PhaseType branch)    | 0.085 ± 0.002 μs | 0.085 ± 0.005 μs  |         1 ± 0.063          |
| canonical(fixed phases)        | 0.108 ± 0.003 μs | 0.108 ± 0.005 μs  |         1 ± 0.054          |
| lower(Exponential)             | 1.06 ± 0.064 μs  | 0.071 ± 0.003 μs  |          15 ± 1.1          |
| lower(Gamma, Erlang branch)    | 0.043 ± 0.002 μs | 0.044 ± 0.001 μs  |       0.977 ± 0.051        |
| lower(Gamma, PhaseType branch) | 0.081 ± 0.001 μs |  0.08 ± 0.001 μs  |        1.01 ± 0.018        |

### Memory

| Benchmark                      |        v0.1.0        |  e8ef68959af0d1...   | v0.1.0 / e8ef68959af0d1... |
|:------------------------------ |:--------------------:|:--------------------:|:--------------------------:|
| canonical(Erlang branch)       | 4  allocs: 0.219 kB  | 4  allocs: 0.219 kB  |             1              |
| canonical(PhaseType branch)    | 4  allocs: 0.188 kB  | 4  allocs: 0.188 kB  |             1              |
| canonical(fixed phases)        | 4  allocs: 0.359 kB  | 4  allocs: 0.359 kB  |             1              |
| lower(Exponential)             | 15  allocs: 0.797 kB | 4  allocs: 0.172 kB  |            4.64            |
| lower(Gamma, Erlang branch)    | 3  allocs: 0.0938 kB | 3  allocs: 0.0938 kB |             1              |
| lower(Gamma, PhaseType branch) | 5  allocs: 0.219 kB  | 5  allocs: 0.219 kB  |             1              |

## time_to_load

### Time

| Benchmark    |      v0.1.0      | e8ef68959af0d1... | v0.1.0 / e8ef68959af0d1... |
|:------------ |:----------------:|:-----------------:|:--------------------------:|
| time_to_load | 0.363 ± 0.0025 s | 0.358 ± 0.0038 s  |        1.01 ± 0.013        |

### Memory

| Benchmark    |        v0.1.0         |   e8ef68959af0d1...   | v0.1.0 / e8ef68959af0d1... |
|:------------ |:---------------------:|:---------------------:|:--------------------------:|
| time_to_load | 0.2 k allocs: 11.8 kB | 0.2 k allocs: 11.8 kB |             1              |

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
k = 3: construction ratio (lowered/native) = 0.982, solve ratio = 0.987
k = 10: construction ratio (lowered/native) = 0.991, solve ratio = 0.941
k = 25: construction ratio (lowered/native) = 0.988, solve ratio = 1.013
```

A ratio near 1 means the generic path costs about the same as writing the chain by hand. Construction runs a flat few percent slower — the extra allocations from the generic phase-species-building loop — and does not grow with the phase count; the ODE solve is at parity, since by the time the system reaches the solver both paths have produced the same list of reactions.

## Reading the history

The plot and table below are generated by the `benchmark-history` CI job on every push to `main` and on tagged releases, and published to the repo's `benchmarks` branch. Each point is a full run of the suite above at that revision; a rising line in a timing panel is a regression, a falling one an improvement.
