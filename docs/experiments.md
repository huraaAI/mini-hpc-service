# Experiments

[← README](../README.md) · [Recorded results](results.md)

Three experiments examined: workload size, execution methods, and parallel performance using a numerical π calculation. 

The number of steps determined the workload: more steps meant more calculation work.

## Common preparation

- All calculations ran on `cn1` as `researcher`, with project files and results in `/shared/project`.
- The Mac stayed awake and both VMs remained running during collection.
- The queue was checked with `squeue`, and other workloads were avoided.
- Code, compiler flags, software, and VM resources stayed unchanged.
- Each configuration had **one warm-up and five measured runs**. Warm-ups were saved separately and excluded.
- Runs were sequential, with an alternating or rotating configuration order.
- Measurements covered **calculation time only**, excluding compilation, submission, queueing, and startup.

## 1. Python workload size

**Question:** How does workload size affect runtime?

| Compared | Execution | Runs per workload |
|---|---|---|
| 20 million vs 100 million steps | Python batch job · `cn1` · 1 CPU | 1 warm-up + 5 measured |

**Collected:** 10 JSON measurements using [run_workload.sh](../scripts/run_workload.sh), which submitted jobs from `ctl`. 

Files were saved under `results/python_workload/`.

## 2. Python execution methods

**Question:** How does calculation time differ between execution methods?

| Compared | Workload | Runs per method |
|---|---|---|
| Direct, `srun`, `sbatch`, and Apptainer through `srun` | Python · 100 million steps · `cn1` | 1 warm-up + 5 measured |

Scheduled runs requested **1 CPU and 256 MB RAM**. Direct execution ran outside Slurm. Native Python was **3.14.0**; container Python was **3.14.11**.

**Collected:** 20 JSON measurements and a Python environment record using [run_execution.sh](../scripts/run_execution.sh). 

The runner ran directly on `cn1`, outside a Slurm allocation, and saved files under `results/python_execution/`.

## 3. OpenMP scaling

**Question:** How much faster is the calculation with two threads instead of one?

| Compared | Workload | Runs per configuration |
|---|---|---|
| 1 CPU/thread vs 2 CPUs/threads | C/OpenMP · 5 billion steps · `cn1` | 1 warm-up + 5 measured |

The program was compiled on `cn1` with `gcc -O2 -fopenmp`. Both configurations used the same executable, with the thread count matched to the allocated CPUs.

**Collected:** 10 CSV measurements and a compiler record using [run_openmp.sh](../scripts/run_openmp.sh), which submitted jobs from `ctl`. 

Files were saved under `results/openmp/`.

<a id="4-generate-one-summary-per-experiment"></a>

## 4. Measurement summaries

[build_reports.py](../scripts/build_reports.py) validated the **40 measurements** and generated one summary per experiment. 

Checks covered missing or duplicate runs, expected configurations, plausible π values, positive timings, and recorded thread counts.

| Experiment | Measurements | Summary |
|---|---:|---|
| Python workload size | 10 | [python_workload_summary.csv](../reports/python_workload_summary.csv) |
| Python execution methods | 20 | [python_execution_summary.csv](../reports/python_execution_summary.csv) |
| OpenMP scaling | 10 | [openmp_summary.csv](../reports/openmp_summary.csv) |

The summaries include median, mean, range, and standard deviation. 

OpenMP speedup was calculated as the one-thread median divided by the two-thread median. Supporting measurements are available in [reports/raw](../reports/raw/).

See [recorded results](results.md) for the findings.
