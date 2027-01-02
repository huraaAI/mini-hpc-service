# Results and interpretation

[← README](../README.md) · [Methodology](experiments.md)

These results are from the original VM lab. They are **calculation times**, not end-to-end service latency. Every configuration has five measured runs; warm-ups and the calibration pilot are excluded.

## 1. Python workload size

**Question:** How does calculation time change when the workload increases?

| Steps | Runs | Median (s) | Mean (s) | Min–max (s) |
|---:|---:|---:|---:|---:|
| 20,000,000 | 5 | 1.730149 | 1.725824 | 1.669643–1.753830 |
| 100,000,000 | 5 | 8.574395 | 8.533847 | 8.234156–8.872260 |

**Answer:** Increasing the Python workload from 20 million to 100 million steps (**5×**) increased median calculation time by approximately **4.96×**. Runtime grew nearly in proportion to the workload.

[Summary CSV](../reports/python_workload_summary.csv) · [Individual runs](../reports/raw/python_workload_runs.csv)

## 2. Python execution methods

**Question:** How does calculation time differ between direct, Slurm-managed, and containerized execution?

All configurations perform 100 million steps on cn1.

| Method | Runs | Median (s) | Mean (s) | Min–max (s) |
|---|---:|---:|---:|---:|
| Direct | 5 | 8.584177 | 8.621100 | 8.456843–9.001022 |
| srun | 5 | 8.445160 | 8.469294 | 8.307538–8.638311 |
| sbatch | 5 | 8.738076 | 8.677700 | 8.407172–8.929591 |
| Container through srun | 5 | 9.194137 | 9.350780 | 9.151361–9.920319 |

**Answer:** Native execution methods had similar median calculation times (**8.45–8.74 s**) and overlapping observed ranges. Container execution took approximately **7.1% longer than direct execution**. Native and container Python builds differ, so this difference cannot be attributed to Apptainer alone. These measurements exclude queueing and launch time.

[Summary CSV](../reports/python_execution_summary.csv) · [Individual runs](../reports/raw/python_execution_runs.csv) · [Python versions](../reports/python-environment.txt)

## 3. OpenMP scaling

**Question:** How much faster is the OpenMP calculation with two threads instead of one?

All configurations perform 5 billion steps using the same compiled C program.

| Threads | Runs | Median (s) | Mean (s) | Min–max (s) | Median speedup |
|---:|---:|---:|---:|---:|---:|
| 1 | 5 | 3.757261 | 3.772081 | 3.746758–3.813954 | 1.000× |
| 2 | 5 | 1.922785 | 1.928495 | 1.916801–1.953117 | 1.954× |

**Answer:** Two threads achieved a **1.954× speedup**, reducing median calculation time by about **48.8%**. This corresponds to approximately **97.7% parallel efficiency**, close to the ideal 2× speedup for this workload on the two-vCPU compute node.

[Summary CSV](../reports/openmp_summary.csv) · [Individual runs](../reports/raw/openmp_runs.csv) · [Compiler record](../reports/openmp-compiler.txt)

## Environment and limitations

| Item | Recorded setting |
|---|---|
| Original host | Apple Silicon MacBook Pro |
| Guests | Fedora 43, aarch64, two VMs |
| Compute VM | 2 vCPUs, 2 GiB RAM; exported Slurm memory setting 1700 MB |
| Native Python | 3.14.0 |
| Container Python | 3.14.11 |
| Compiler | GCC 15.3.1; `-O2 -fopenmp` |
| Accounting/affinity | Exported Slurm config uses cgroup accounting and task/cgroup + task/affinity |

- **Timing scope:** Results cover the calculation only, excluding queueing and startup. Direct execution runs outside Slurm's resource allocation.
- **VM conditions and sample size:** Host activity and VM scheduling can affect timings. Five measured runs per configuration describe this environment; they do not establish general performance guarantees.
- **Software differences:** Native and container Python builds differ. Python and C also use different implementations and workload sizes, so their times are not an isolated language comparison.
- **Reproducibility:** These are the original measurements; documentation changes did not rerun the benchmarks. The original cgroup configuration and container image digest were not supplied, so exact reproduction is not guaranteed.

## Verify the statistics

Optionally, recalculate the summaries from the included raw data. Run from the repository root:

```bash
python3 scripts/build_reports.py --from-raw reports/raw --output /tmp/mini-hpc-reports
```

The included raw data has 10 workload, 20 execution-method, and 10 OpenMP measurements. This command checks expected configurations, plausible π values, and positive finite timings before recalculating the summaries. The submitted raw CSVs are kept unchanged.
