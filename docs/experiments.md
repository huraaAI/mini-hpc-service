# Three separate experiments

[← README](../README.md) · [Recorded results](results.md)

Each experiment changes one main factor. All computation happens on cn1. One warm-up per configuration is saved separately and excluded; five measured runs are retained. Runs are sequential and the configuration order alternates or rotates to reduce order bias.

## Common preparation

- Complete [setup](setup.md) and deploy at `/shared/project`.
- Use the `researcher` account.
- Keep the Mac awake, the VMs running, and the terminal connected.
- Check `squeue`; do not submit other work during the experiment.
- Use an otherwise idle host/node. An empty Slurm queue does not detect other non-Slurm activity or prevent another user from submitting work later.
- Do not change source, compiler flags, VM resources, or software during a collection.
- The runners intentionally refuse to overwrite an existing experiment directory.

The supplied durations were chosen after a 100-million-step Python pilot took about 8.8 seconds. A different machine may need recalibration; if sizes change, update report validation and label the new experiment separately.

## 1. Python workload size

**Question:** how does calculation size affect runtime?

| Fixed | Changed |
|---|---|
| Native Python, batch execution, one CPU, cn1 | 20 million vs 100 million steps |

**ctl, researcher, outside a Slurm allocation**:

```bash
bash /shared/project/scripts/run_workload.sh
```

[Runner](../scripts/run_workload.sh) → [batch job](../jobs/python_native.sh) → [calculation](../scripts/calculate_pi.py).

Expected: 2 warm-ups and **10 measured JSON files** under `results/python_workload/`.

## 2. Python execution methods

**Question:** how does calculation time differ between execution environments?

| Method | Execution |
|---|---|
| `direct` | Native Python without a Slurm allocation |
| `srun` | Native Python in a foreground Slurm task |
| `sbatch` | Native Python in a batch job (which launches an srun step) |
| `container` | Container Python through srun and Apptainer |

All use 100 million steps. Scheduled cases request one CPU and 256 MB. Direct Python remains a sequential process but is not contained by a Slurm CPU/memory allocation.

**cn1, researcher, outside a Slurm allocation**:

```bash
bash /shared/project/scripts/run_execution.sh
```

[Runner](../scripts/run_execution.sh). If entering cn1 through Vagrant as vagrant, use `sudo su - researcher` first. Do **not** wrap the entire runner in `srun` or `sbatch`: its direct case must be outside Slurm.

Expected: 4 warm-ups and **20 measured JSON files** under `results/python_execution/`, plus `environment.txt`.

**Timing scope:** JSON measures only the calculation, not submission, queueing, Python startup, or Apptainer startup. `sbatch --wait` serializes runs; submission-to-completion time is not recorded.

Native Python was 3.14.0 and container Python 3.14.11. Both builds and supporting libraries can differ. This is an execution-environment comparison, not an isolated container-overhead measurement.

## 3. OpenMP scaling

**Question:** does dividing the same C calculation between two threads reduce runtime?

| Fixed | Changed |
|---|---|
| 5 billion steps, C/OpenMP, compiler flags, cn1 | One CPU/thread vs two CPUs/threads |

**ctl, researcher, outside a Slurm allocation**:

```bash
bash /shared/project/scripts/run_openmp.sh
```

[Runner](../scripts/run_openmp.sh) compiles [the program](../scripts/pi_openmp.c) on cn1 with `gcc -O2 -fopenmp`, then submits [the job](../jobs/openmp.sh). Compilation time is excluded.

`OMP_NUM_THREADS` matches `SLURM_CPUS_PER_TASK`. `OMP_DYNAMIC=FALSE` prevents automatic reduction of the requested team size. Core placement/binding and Slurm task affinity depend on the node topology and configuration; the program records its actual thread count for validation.

Expected: 2 warm-ups and **10 measured single-row CSV files** under `results/openmp/`, plus `compiler.txt`.

No second compute VM is needed: OpenMP uses shared-memory threads on one node. Multiple independent copies of a program are a throughput experiment, not the same as parallelizing a single calculation.

## 4. Generate one summary per experiment

After all three finish, **ctl, researcher**:

```bash
python3 /shared/project/scripts/build_reports.py
```

The [report generator](../scripts/build_reports.py) validates:

- Exactly the expected 10 + 20 + 10 measured results and filenames.
- No duplicate configurations/runs.
- Workload sizes, reported OpenMP thread counts, finite positive times.
- A plausible π estimate and recorded Python hostname `cn1`.

It then saves three independent summaries and three supporting raw CSVs under `reports/`. A bad measurement stops validation; do not silently discard it to make a report pass.

| Column | Meaning |
|---|---|
| `runs` | Five measured runs per configuration |
| `median_seconds` | Main comparison statistic |
| `mean_seconds` | Arithmetic average |
| `min_seconds`, `max_seconds` | Observed range |
| `stdev_seconds` | Sample standard deviation |
| `speedup_vs_one_thread` | OpenMP one-thread median / this configuration's median |

`threads=1` in Python raw CSVs describes the sequential workload design; it is not a measured Python thread count. OpenMP thread counts are measured. OpenMP hostname fields remain blank because those original outputs did not record hostnames.

## 5. Recalculate the committed results offline

From a repository checkout on any machine with Python 3.10+:

```bash
python3 scripts/build_reports.py --from-raw reports/raw --output /tmp/mini-hpc-reports
```

This validates the submitted CSV evidence and recalculates statistics without rerunning workloads. It refuses to overwrite the raw input directory. No external Python packages are needed.

## 6. Repeat without losing an earlier run

On ctl as researcher, archive only a completed experiment before deliberately rerunning it:

```bash
mkdir -p /shared/project/archive
mv /shared/project/results/python_workload \
  "/shared/project/archive/python_workload-$(date +%Y%m%d-%H%M%S)"
```

Use the corresponding name for the other experiments. Do not move live job directories. Generate/export the previous reports first; rebuilding reports replaces derived output files. The repository ignores generated `results/` and `archive/` directories.

## Evidence provenance

The submitted CSVs came from the original `/shared/project/experiments/comparison-v1` deployment. Their `source` columns are relative records such as `results/python_execution/measured/direct-run-1.json`; those original individual JSON/CSV files are not included in Git. Repository runtime paths were subsequently flattened to `/shared/project`. Committed raw CSVs preserve the supplied numerical evidence, and the new report tool can reproduce the summaries from those CSVs.
