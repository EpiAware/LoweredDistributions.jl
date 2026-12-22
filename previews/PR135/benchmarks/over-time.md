# Performance over time

How `LoweredDistributions`'s benchmark suites have moved across recent revisions: an overall summary across the package first, then one section per suite.

## Summary

Each benchmark suite's headline timing across recent revisions.

| Suite        | Median ratio | Trend | Status |
|:------------ |:------------:|:-----:|:------:|
| AD gradients |     8.16     |   ↗   | ⚠ reg  |
| Bridges      |     1.23     |   ↗   | ⚠ reg  |
| Evaluation   |     0.38     |   ↘   |   ok   |
| Lowering     |    11.83     |   ↗   | ⚠ reg  |
| time_to_load |     2.78     |   ↗   | ⚠ reg  |

_Ratio: latest vs oldest shown revision (1.00 = no change, higher = slower/larger). ⚠ reg = at/above the regression threshold._

_Tables below show the most recent 3 revisions, columns labelled by commit date._

## AD gradients

### Time

| Benchmark                                                                            |       v0.1.0       | 0ff8382c1eaf16...  | v0.1.0 / 0ff8382c1eaf16... |
|:------------------------------------------------------------------------------------ |:------------------:|:------------------:|:--------------------------:|
| ctmc(specs...) builder + transition_probability gradient/Enzyme forward              |   24.9 ± 5.2 μs    |   15.5 ± 5.5 μs    |        1.61 ± 0.66         |
| ctmc(specs...) builder + transition_probability gradient/Enzyme reverse              | 0.065 ± 0.0089 ms  | 0.0425 ± 0.0092 ms |        1.53 ± 0.39         |
| ctmc(specs...) builder + transition_probability gradient/ForwardDiff                 |   14.2 ± 4.3 μs    |   9.27 ± 4.5 μs    |        1.53 ± 0.88         |
| ctmc(specs...) builder + transition_probability gradient/Mooncake forward            |  0.266 ± 0.03 ms   |  0.162 ± 0.015 ms  |        1.64 ± 0.24         |
| ctmc(specs...) builder + transition_probability gradient/Mooncake reverse            |  0.875 ± 0.073 ms  |  0.397 ± 0.057 ms  |         2.2 ± 0.37         |
| ctmc(specs...) builder + transition_probability gradient/ReverseDiff (tape)          | 0.0765 ± 0.013 ms  |  0.071 ± 0.014 ms  |        1.08 ± 0.28         |
| lower(composer) joint-CTMC transition gradient/Enzyme forward                        | 0.0498 ± 0.0038 ms |    30.7 ± 3 μs     |         1.62 ± 0.2         |
| lower(composer) joint-CTMC transition gradient/Enzyme reverse                        |  0.181 ± 0.019 ms  |  0.146 ± 0.014 ms  |        1.24 ± 0.18         |
| lower(composer) joint-CTMC transition gradient/ForwardDiff                           |   24.7 ± 4.8 μs    |   20.3 ± 4.7 μs    |        1.22 ± 0.37         |
| lower(composer) joint-CTMC transition gradient/Mooncake forward                      |  0.545 ± 0.052 ms  |  0.304 ± 0.029 ms  |        1.79 ± 0.24         |
| lower(composer) joint-CTMC transition gradient/Mooncake reverse                      |   1.52 ± 0.13 ms   |  0.95 ± 0.075 ms   |         1.6 ± 0.18         |
| lower(composer) scalar-composer survival gradient/Enzyme forward                     |   27.8 ± 2.5 μs    |    10.6 ± 2 μs     |        2.63 ± 0.54         |
| lower(composer) scalar-composer survival gradient/Enzyme reverse                     | 0.102 ± 0.0063 ms  | 0.0586 ± 0.0038 ms |        1.75 ± 0.16         |
| lower(composer) scalar-composer survival gradient/ForwardDiff                        |   10.3 ± 2.5 μs    |   6.33 ± 2.5 μs    |        1.62 ± 0.74         |
| lower(composer) scalar-composer survival gradient/Mooncake forward                   |  0.402 ± 0.044 ms  |  0.196 ± 0.017 ms  |        2.05 ± 0.28         |
| lower(composer) scalar-composer survival gradient/Mooncake reverse                   |  1.13 ± 0.078 ms   |  0.503 ± 0.05 ms   |        2.25 ± 0.27         |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Enzyme forward         |   5.94 ± 1.7 μs    |   5.86 ± 1.5 μs    |        1.01 ± 0.39         |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Enzyme reverse         | 0.0403 ± 0.0034 ms | 0.0417 ± 0.0031 ms |        0.965 ± 0.11        |
| lower(dist) adaptive Erlang survival gradient (integer shape)/ForwardDiff            |    2.98 ± 2 μs     |   3.08 ± 2.1 μs    |        0.969 ± 0.93        |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Mooncake forward       | 0.0549 ± 0.0076 ms | 0.0543 ± 0.0076 ms |         1.01 ± 0.2         |
| lower(dist) adaptive Erlang survival gradient (integer shape)/Mooncake reverse       |  0.132 ± 0.015 ms  |  0.13 ± 0.016 ms   |        1.02 ± 0.17         |
| lower(dist) adaptive Erlang survival gradient (integer shape)/ReverseDiff (tape)     | 0.0688 ± 0.012 ms  | 0.0679 ± 0.012 ms  |        1.01 ± 0.25         |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Enzyme forward     |   6.21 ± 1.9 μs    |   5.89 ± 1.4 μs    |        1.05 ± 0.41         |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Enzyme reverse     | 0.0378 ± 0.0033 ms | 0.0379 ± 0.0029 ms |        0.998 ± 0.11        |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/ForwardDiff        |   1.97 ± 0.3 μs    |   1.93 ± 0.29 μs   |        1.02 ± 0.22         |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Mooncake forward   | 0.0512 ± 0.0068 ms | 0.0487 ± 0.007 ms  |        1.05 ± 0.21         |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/Mooncake reverse   |  0.105 ± 0.012 ms  |  0.101 ± 0.013 ms  |        1.04 ± 0.18         |
| lower(dist) adaptive Erlang survival gradient (non-integer shape)/ReverseDiff (tape) | 0.0338 ± 0.0066 ms | 0.0329 ± 0.0063 ms |        1.02 ± 0.28         |
| lower(dist) adaptive-dispatch survival gradient/Enzyme forward                       |   6.18 ± 1.9 μs    |   6.44 ± 1.7 μs    |        0.96 ± 0.39         |
| lower(dist) adaptive-dispatch survival gradient/Enzyme reverse                       | 0.0386 ± 0.0039 ms | 0.0395 ± 0.0037 ms |        0.979 ± 0.13        |
| lower(dist) adaptive-dispatch survival gradient/ForwardDiff                          |   2.1 ± 0.33 μs    |     2 ± 0.3 μs     |        1.05 ± 0.23         |
| lower(dist) adaptive-dispatch survival gradient/Mooncake forward                     | 0.0403 ± 0.0059 ms | 0.0389 ± 0.0053 ms |        1.03 ± 0.21         |
| lower(dist) adaptive-dispatch survival gradient/Mooncake reverse                     |  0.0878 ± 0.01 ms  | 0.0858 ± 0.0096 ms |        1.02 ± 0.17         |
| lower(dist) adaptive-dispatch survival gradient/ReverseDiff (tape)                   | 0.0345 ± 0.0082 ms | 0.0342 ± 0.0074 ms |        1.01 ± 0.32         |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Enzyme forward                  |   6.33 ± 1.9 μs    |   6.03 ± 1.5 μs    |        1.05 ± 0.41         |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Enzyme reverse                  | 0.0389 ± 0.0032 ms |  0.039 ± 0.004 ms  |        0.998 ± 0.13        |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/ForwardDiff                     |   2.06 ± 0.31 μs   |     2 ± 0.3 μs     |        1.03 ± 0.22         |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Mooncake forward                |  0.044 ± 0.006 ms  | 0.0418 ± 0.0063 ms |        1.05 ± 0.22         |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/Mooncake reverse                | 0.0918 ± 0.0099 ms | 0.0905 ± 0.011 ms  |        1.02 ± 0.16         |
| lower(dist, PhaseType) survival gradient (c² &gt; 1)/ReverseDiff (tape)              | 0.0393 ± 0.0077 ms | 0.0385 ± 0.008 ms  |        1.02 ± 0.29         |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Enzyme forward                     |   5.75 ± 1.7 μs    |   5.67 ± 1.3 μs    |        1.01 ± 0.38         |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Enzyme reverse                     | 0.0351 ± 0.0032 ms | 0.0354 ± 0.0035 ms |        0.991 ± 0.13        |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/ForwardDiff                        |    3.08 ± 2 μs     |   2.95 ± 2.1 μs    |        1.04 ± 0.99         |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Mooncake forward                   | 0.0495 ± 0.0073 ms | 0.0483 ± 0.0073 ms |        1.03 ± 0.22         |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/Mooncake reverse                   |  0.126 ± 0.039 ms  |   0.14 ± 0.04 ms   |        0.901 ± 0.38        |
| lower(dist, PhaseType) survival gradient (c² ≤ 1)/ReverseDiff (tape)                 | 0.0681 ± 0.012 ms  | 0.0677 ± 0.012 ms  |        1.01 ± 0.26         |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Enzyme forward          |    13.4 ± 2 μs     |   13.6 ± 2.3 μs    |        0.985 ± 0.22        |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Enzyme reverse          | 0.0558 ± 0.0044 ms | 0.0621 ± 0.0043 ms |       0.898 ± 0.094        |
| lower(dist, PhaseType; phases) fixed-count survival gradient/ForwardDiff             |   11.1 ± 4.1 μs    |   11.3 ± 6.1 μs    |        0.979 ± 0.64        |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Mooncake forward        | 0.0614 ± 0.0038 ms | 0.0603 ± 0.0036 ms |        1.02 ± 0.088        |
| lower(dist, PhaseType; phases) fixed-count survival gradient/Mooncake reverse        |  0.174 ± 0.014 ms  |  0.174 ± 0.017 ms  |        0.995 ± 0.12        |
| lower(dist, PhaseType; phases) fixed-count survival gradient/ReverseDiff (tape)      |  0.161 ± 0.018 ms  |  0.162 ± 0.018 ms  |        0.989 ± 0.16        |
| matrix_exp/transition_probability direct gradient/Enzyme forward                     |    15 ± 5.8 μs     |   15.3 ± 5.4 μs    |        0.981 ± 0.52        |
| matrix_exp/transition_probability direct gradient/Enzyme reverse                     | 0.0366 ± 0.0032 ms | 0.0387 ± 0.0042 ms |        0.946 ± 0.13        |
| matrix_exp/transition_probability direct gradient/ForwardDiff                        |   7.64 ± 4.2 μs    |   8.13 ± 4.4 μs    |        0.94 ± 0.73         |
| matrix_exp/transition_probability direct gradient/Mooncake forward                   | 0.0657 ± 0.0059 ms | 0.0661 ± 0.0075 ms |        0.994 ± 0.14        |
| matrix_exp/transition_probability direct gradient/Mooncake reverse                   |  0.116 ± 0.014 ms  |  0.116 ± 0.013 ms  |        0.994 ± 0.16        |
| matrix_exp/transition_probability direct gradient/ReverseDiff (tape)                 | 0.0688 ± 0.012 ms  | 0.0681 ± 0.011 ms  |        1.01 ± 0.24         |
| ode_problem solve survival gradient (PhaseType)/ForwardDiff                          | 0.104 ± 0.0021 ms  |  0.106 ± 0.004 ms  |       0.986 ± 0.042        |
| ode_problem solve survival gradient (PhaseType)/Mooncake forward                     |  0.112 ± 0.014 s   |  0.108 ± 0.017 s   |        1.04 ± 0.21         |
| ode_problem solve survival gradient (PhaseType, direct)/ForwardDiff                  | 0.105 ± 0.0044 ms  | 0.104 ± 0.0023 ms  |        1.01 ± 0.048        |
| ode_problem solve survival gradient (PhaseType, direct)/Mooncake forward             |  0.112 ± 0.016 s   |  0.106 ± 0.018 s   |        1.06 ± 0.23         |
| phase_type hyperexponential (α, S) gradient/Enzyme forward                           |   2.7 ± 0.29 μs    |   2.67 ± 0.3 μs    |        1.01 ± 0.16         |
| phase_type hyperexponential (α, S) gradient/Enzyme reverse                           |  0.731 ± 0.057 μs  |   0.7 ± 0.036 μs   |        1.04 ± 0.098        |
| phase_type hyperexponential (α, S) gradient/ForwardDiff                              |  0.35 ± 0.022 μs   |  0.329 ± 0.005 μs  |        1.06 ± 0.069        |
| phase_type hyperexponential (α, S) gradient/Mooncake forward                         |   10.8 ± 0.5 μs    |   10.8 ± 0.43 μs   |         1 ± 0.061          |
| phase_type hyperexponential (α, S) gradient/Mooncake reverse                         |   9.37 ± 0.57 μs   |   9.43 ± 0.56 μs   |       0.993 ± 0.084        |
| phase_type hyperexponential (α, S) gradient/ReverseDiff (tape)                       |   5.78 ± 0.23 μs   |   5.77 ± 0.23 μs   |         1 ± 0.056          |
| update(CTMC, rates) transition gradient/Enzyme forward                               |   13.8 ± 3.5 μs    |   13.6 ± 6.3 μs    |        1.01 ± 0.53         |
| update(CTMC, rates) transition gradient/Enzyme reverse                               | 0.0422 ± 0.013 ms  | 0.0487 ± 0.0036 ms |        0.865 ± 0.27        |
| update(CTMC, rates) transition gradient/ForwardDiff                                  |    7.13 ± 4 μs     |    7.07 ± 4 μs     |        1.01 ± 0.81         |
| update(CTMC, rates) transition gradient/Mooncake forward                             | 0.0728 ± 0.0078 ms | 0.073 ± 0.0072 ms  |        0.996 ± 0.15        |
| update(CTMC, rates) transition gradient/Mooncake reverse                             |  0.124 ± 0.019 ms  |  0.121 ± 0.018 ms  |        1.03 ± 0.22         |
| update(CTMC, rates) transition gradient/ReverseDiff (tape)                           | 0.0651 ± 0.0075 ms | 0.0638 ± 0.0077 ms |        1.02 ± 0.17         |
| update(Coxian, rates) survival gradient/Enzyme forward                               |   7.67 ± 2.2 μs    |   7.64 ± 1.9 μs    |          1 ± 0.38          |
| update(Coxian, rates) survival gradient/Enzyme reverse                               | 0.0454 ± 0.0068 ms | 0.0417 ± 0.008 ms  |        1.09 ± 0.27         |
| update(Coxian, rates) survival gradient/ForwardDiff                                  |   2.38 ± 0.64 μs   |   2.35 ± 0.61 μs   |        1.01 ± 0.38         |
| update(Coxian, rates) survival gradient/Mooncake forward                             | 0.0543 ± 0.0093 ms | 0.0524 ± 0.0093 ms |        1.04 ± 0.26         |
| update(Coxian, rates) survival gradient/Mooncake reverse                             | 0.0983 ± 0.014 ms  | 0.0942 ± 0.012 ms  |         1.04 ± 0.2         |
| update(Coxian, rates) survival gradient/ReverseDiff (tape)                           | 0.0326 ± 0.0076 ms |   31.4 ± 6.5 μs    |        1.04 ± 0.32         |
| update(ErlangChain, rates) survival gradient/Enzyme forward                          |   6.03 ± 1.1 μs    |   5.96 ± 1.1 μs    |        1.01 ± 0.26         |
| update(ErlangChain, rates) survival gradient/Enzyme reverse                          | 0.041 ± 0.0031 ms  | 0.0446 ± 0.0036 ms |        0.919 ± 0.1         |
| update(ErlangChain, rates) survival gradient/ForwardDiff                             |    2.96 ± 2 μs     |    2.94 ± 2 μs     |        1.01 ± 0.96         |
| update(ErlangChain, rates) survival gradient/Mooncake forward                        | 0.0581 ± 0.008 ms  | 0.0557 ± 0.0085 ms |        1.04 ± 0.21         |
| update(ErlangChain, rates) survival gradient/Mooncake reverse                        |  0.126 ± 0.017 ms  |  0.121 ± 0.014 ms  |        1.04 ± 0.18         |
| update(ErlangChain, rates) survival gradient/ReverseDiff (tape)                      | 0.0661 ± 0.012 ms  | 0.0658 ± 0.013 ms  |        1.01 ± 0.27         |
| update(PhaseType, [α; vec(S)]) survival gradient/Enzyme forward                      |   7.52 ± 2.1 μs    |   7.29 ± 1.8 μs    |        1.03 ± 0.38         |
| update(PhaseType, [α; vec(S)]) survival gradient/Enzyme reverse                      | 0.0409 ± 0.0085 ms | 0.0406 ± 0.0076 ms |        1.01 ± 0.28         |
| update(PhaseType, [α; vec(S)]) survival gradient/ForwardDiff                         |   2.26 ± 0.42 μs   |   2.22 ± 0.44 μs   |        1.02 ± 0.28         |
| update(PhaseType, [α; vec(S)]) survival gradient/Mooncake forward                    | 0.0516 ± 0.0085 ms | 0.0501 ± 0.0081 ms |        1.03 ± 0.24         |
| update(PhaseType, [α; vec(S)]) survival gradient/Mooncake reverse                    |  0.093 ± 0.013 ms  | 0.0899 ± 0.013 ms  |         1.03 ± 0.2         |
| update(PhaseType, [α; vec(S)]) survival gradient/ReverseDiff (tape)                  |   28.8 ± 5.7 μs    |   27.9 ± 3.9 μs    |        1.03 ± 0.25         |
| lower(composer) joint-CTMC transition gradient/ReverseDiff (tape)                    |                    |  0.219 ± 0.021 ms  |                            |
| lower(composer) scalar-composer survival gradient/ReverseDiff (tape)                 |                    | 0.0806 ± 0.012 ms  |                            |

### Memory

| Benchmark                                                                            |          v0.1.0           |     0ff8382c1eaf16...     | v0.1.0 / 0ff8382c1eaf16... |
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
| lower(composer) scalar-composer survival gradient/Enzyme reverse                     | 0.914 k allocs: 0.082 MB  | 0.674 k allocs: 0.0739 MB |            1.11            |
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
| ode_problem solve survival gradient (PhaseType)/ForwardDiff                          |  0.165 k allocs: 8.51 kB  |  0.165 k allocs: 8.51 kB  |             1              |
| ode_problem solve survival gradient (PhaseType)/Mooncake forward                     | 0.978 M allocs: 0.219 GB  | 0.978 M allocs: 0.219 GB  |             1              |
| ode_problem solve survival gradient (PhaseType, direct)/ForwardDiff                  |  0.173 k allocs: 8.85 kB  |  0.173 k allocs: 8.85 kB  |             1              |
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

| Benchmark                    |       v0.1.0       | 0ff8382c1eaf16... | v0.1.0 / 0ff8382c1eaf16... |
|:---------------------------- |:------------------:|:-----------------:|:--------------------------:|
| jump_problem (JumpProcesses) |  0.811 ± 0.13 μs   |  0.852 ± 0.21 μs  |        0.952 ± 0.28        |
| ode_problem (SciMLBase)      |   14.3 ± 0.32 μs   |  14.2 ± 0.36 μs   |         1 ± 0.034          |
| reaction_system (Catalyst)   | 0.0587 ± 0.0049 ms | 0.0542 ± 0.003 ms |        1.08 ± 0.11         |

### Memory

| Benchmark                    |         v0.1.0          |    0ff8382c1eaf16...    | v0.1.0 / 0ff8382c1eaf16... |
|:---------------------------- |:-----------------------:|:-----------------------:|:--------------------------:|
| jump_problem (JumpProcesses) | 0.053 k allocs: 2.41 kB | 0.055 k allocs: 2.5 kB  |           0.963            |
| ode_problem (SciMLBase)      | 0.083 k allocs: 3.44 kB | 0.083 k allocs: 3.44 kB |             1              |
| reaction_system (Catalyst)   | 0.691 k allocs: 26.2 kB | 0.663 k allocs: 26.1 kB |            1.01            |

## Evaluation

### Time

| Benchmark                             |     v0.1.0     | 0ff8382c1eaf16... | v0.1.0 / 0ff8382c1eaf16... |
|:------------------------------------- |:--------------:|:-----------------:|:--------------------------:|
| ctmc builder + transition_probability | 2.44 ± 0.67 μs |  2.45 ± 0.68 μs   |        0.996 ± 0.39        |
| phase-type matrix_exp                 |   2.8 ± 3 μs   |   2.83 ± 2.5 μs   |        0.986 ± 1.4         |

### Memory

| Benchmark                             |         v0.1.0          |    0ff8382c1eaf16...    | v0.1.0 / 0ff8382c1eaf16... |
|:------------------------------------- |:-----------------------:|:-----------------------:|:--------------------------:|
| ctmc builder + transition_probability | 0.11 k allocs: 7.69 kB  | 0.11 k allocs: 7.69 kB  |             1              |
| phase-type matrix_exp                 | 0.114 k allocs: 6.22 kB | 0.114 k allocs: 6.22 kB |             1              |

## Lowering

### Time

| Benchmark                      |      v0.1.0      | 0ff8382c1eaf16... | v0.1.0 / 0ff8382c1eaf16... |
|:------------------------------ |:----------------:|:-----------------:|:--------------------------:|
| canonical(Erlang branch)       | 0.095 ± 0.004 μs |  0.09 ± 0.011 μs  |        1.06 ± 0.14         |
| canonical(PhaseType branch)    | 0.085 ± 0.002 μs |  0.08 ± 0.01 μs   |        1.06 ± 0.14         |
| canonical(fixed phases)        | 0.108 ± 0.003 μs |  0.11 ± 0.01 μs   |       0.982 ± 0.093        |
| lower(Exponential)             | 1.06 ± 0.064 μs  |  0.06 ± 0.01 μs   |         17.7 ± 3.1         |
| lower(Gamma, Erlang branch)    | 0.043 ± 0.002 μs |  0.04 ± 0.01 μs   |        1.07 ± 0.27         |
| lower(Gamma, PhaseType branch) | 0.081 ± 0.001 μs |  0.07 ± 0.001 μs  |        1.16 ± 0.022        |

### Memory

| Benchmark                      |        v0.1.0        |  0ff8382c1eaf16...   | v0.1.0 / 0ff8382c1eaf16... |
|:------------------------------ |:--------------------:|:--------------------:|:--------------------------:|
| canonical(Erlang branch)       | 4  allocs: 0.219 kB  | 4  allocs: 0.219 kB  |             1              |
| canonical(PhaseType branch)    | 4  allocs: 0.188 kB  | 4  allocs: 0.188 kB  |             1              |
| canonical(fixed phases)        | 4  allocs: 0.359 kB  | 4  allocs: 0.359 kB  |             1              |
| lower(Exponential)             | 15  allocs: 0.797 kB | 4  allocs: 0.172 kB  |            4.64            |
| lower(Gamma, Erlang branch)    | 3  allocs: 0.0938 kB | 3  allocs: 0.0938 kB |             1              |
| lower(Gamma, PhaseType branch) | 5  allocs: 0.219 kB  | 5  allocs: 0.219 kB  |             1              |

## time_to_load

### Time

| Benchmark    |      v0.1.0      | 0ff8382c1eaf16... | v0.1.0 / 0ff8382c1eaf16... |
|:------------ |:----------------:|:-----------------:|:--------------------------:|
| time_to_load | 0.363 ± 0.0025 s |  0.36 ± 0.0014 s  |       1.01 ± 0.0078        |

### Memory

| Benchmark    |        v0.1.0         |   0ff8382c1eaf16...   | v0.1.0 / 0ff8382c1eaf16... |
|:------------ |:---------------------:|:---------------------:|:--------------------------:|
| time_to_load | 0.2 k allocs: 11.8 kB | 0.2 k allocs: 11.8 kB |             1              |

## Per-benchmark timelines

&lt;details&gt; &lt;summary&gt;Show 6 plots&lt;/summary&gt;

&lt;/details&gt;

## About these benchmarks

`LoweredDistributions` benchmarks its lowering hot paths to track performance over time.

## What the suite covers
- **Lowering**: the adaptive [`lower`](/lib/public#LoweredDistributions.lower) dispatch on both sides of the `c²` split (an `ErlangChain` fit and a `PhaseType` hyperexponential fit), and the type-stable canonical [`lower(dist, PhaseType)`](/extensions/censored-distributions#LoweredDistributions.lower-Tuple{Union{CensoredDistributions.IntervalCensored,%20CensoredDistributions.PrimaryCensored}}) form, including the AD-stable fixed-phase-count path.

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
using LoweredDistributions: reaction_system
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
k = 3: construction ratio (lowered/native) = 0.962, solve ratio = 1.239
k = 10: construction ratio (lowered/native) = 0.987, solve ratio = 0.959
k = 25: construction ratio (lowered/native) = 0.983, solve ratio = 1.012
```

A ratio near 1 means the generic path costs about the same as writing the chain by hand. Construction runs a flat few percent slower — the extra allocations from the generic phase-species-building loop — and does not grow with the phase count; the ODE solve is at parity, since by the time the system reaches the solver both paths have produced the same list of reactions.

## Reading the history

The plot and table below are generated by the `benchmark-history` CI job on every push to `main` and on tagged releases, and published to the repo's `benchmarks` branch. Each point is a full run of the suite above at that revision; a rising line in a timing panel is a regression, a falling one an improvement.
