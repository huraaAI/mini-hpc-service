# Results and interpretation

[← README](../README.md) · [Methodology](experiments.md)

These results are from the original VM lab. They are **calculation times**, not end-to-end service latency. Every configuration has five measured runs; warm-ups and the calibration pilot are excluded.

## 1. Python workload size

| Steps | Runs | Median (s) | Mean (s) | Min–max (s) |
|---:|---:|---:|---:|---:|
| 20,000,000 | 5 | 1.730149 | 1.725824 | 1.669643–1.753830 |
| 100,000,000 | 5 | 8.574395 | 8.533847 | 8.234156–8.872260 |

Five times the calculation steps took approximately **4.96×** the median time. This is consistent with the sequential loop doing proportionally more work; it is not a parallel speedup measurement.

[Summary CSV](../reports/python_workload_summary.csv) · [Individual runs](../reports/raw/python_workload_runs.csv)

## 2. Python execution methods

All configurations perform 100 million steps on cn1.

| Method | Runs | Median (s) | Mean (s) | Min–max (s) |
|---|---:|---:|---:|---:|
| Direct | 5 | 8.584177 | 8.621100 | 8.456843–9.001022 |
| srun | 5 | 8.445160 | 8.469294 | 8.307538–8.638311 |
| sbatch | 5 | 8.738076 | 8.677700 | 8.407172–8.929591 |
| Container through srun | 5 | 9.194137 | 9.350780 | 9.151361–9.920319 |

Native results overlap in range. This experiment does not establish that srun makes Python faster or that batch scheduling makes the calculation slower. The container environment had a higher observed median, but Python versions/builds differ, so attributing the difference to Apptainer alone would be unsupported.

No queueing, launch, image download, or container startup time is included. Slurm's principal purpose here is controlled resource allocation and execution, not accelerating a sequential calculation.

[Summary CSV](../reports/python_execution_summary.csv) · [Individual runs](../reports/raw/python_execution_runs.csv) · [Python versions](../reports/python-environment.txt)

## 3. OpenMP scaling

All configurations perform 5 billion steps using the same compiled C program.

| Threads | Runs | Median (s) | Mean (s) | Min–max (s) | Median speedup |
|---:|---:|---:|---:|---:|---:|
| 1 | 5 | 3.757261 | 3.772081 | 3.746758–3.813954 | 1.000× |
| 2 | 5 | 1.922785 | 1.928495 | 1.916801–1.953117 | 1.954× |

Two threads reduced median calculation time by about **48.8%**, with approximately **97.7% parallel efficiency** relative to an ideal 2× speedup. These values describe this specific calculation and VM environment.

Small differences in the π estimate arise because floating-point addition is order-dependent.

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

- Host activity, VM scheduling, thermal conditions, and CPU frequency were not fully controlled or recorded.
- The queue check does not detect unrelated non-Slurm processes.
- Five observations support descriptive statistics, not broad statistical significance claims.
- The direct case is not resource-contained by Slurm; the scheduled cases are configured differently at that level.
- Python and C have different implementations, compilation, and workload sizes. Do not compare their times as an isolated language benchmark.
- The exported cgroup configuration file and container image digest were not supplied. Do not claim exact bit-for-bit reproducibility.
- Source paths were flattened after the experiment; no new VM benchmark runs were performed while preparing the repository.

## Verify the statistics

```bash
python3 scripts/build_reports.py --from-raw reports/raw --output /tmp/mini-hpc-reports
```

The included raw data has 10 workload, 20 execution-method, and 10 OpenMP measurements. This command verifies expected configurations, correct π values, and positive finite timings before recalculating the summaries. The submitted raw CSVs are kept unchanged.
