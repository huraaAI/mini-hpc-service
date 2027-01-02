# Experiments

[← README](../README.md) · [Recorded results](results.md)

Three experiments use a numerical π calculation to examine workload size, execution methods, and parallel performance. The step count controls how many iterations the calculation performs: more steps mean more work.

All calculations run on `cn1`. Each configuration has **one warm-up and five measured runs**, producing **40 measured results** in total. Warm-ups are saved separately and excluded from the summaries. Runs execute sequentially, with the configuration order alternating or rotating to reduce order effects.

**Timing:** Measurements cover calculation time only. They exclude compilation, job submission, queueing, and program or container startup.

## Common preparation

- Complete [setup](setup.md), including the files and container under `/shared/project`.
- Run the commands as `researcher`, outside an existing Slurm allocation.
- Keep the Mac awake, both VMs running, and the terminal connected.
- Check `squeue` and keep the host and compute node otherwise idle. Run one experiment at a time.
- Keep the code, compiler flags, software, and VM resources unchanged throughout the experiments.

The runners refuse to overwrite an existing experiment directory. Preserve previous results before repeating an experiment. If you change workload sizes, update the report validation and keep the new results separate from the published measurements.

## 1. Python workload size

**Question:** How does calculation time change when the workload increases?

| Setting | Configuration |
|---|---|
| Program | [Python π calculation](../scripts/calculate_pi.py) |
| Execution | Slurm batch job on `cn1`, one CPU |
| Compared | 20 million and 100 million steps |

**Run on:** `ctl` · **User:** `researcher`

```bash
bash /shared/project/scripts/run_workload.sh
```

The [runner](../scripts/run_workload.sh) submits the [Python batch job](../jobs/python_native.sh) for each workload size.

**Output:** Two warm-ups and **10 measured JSON files** under `results/python_workload/`.

## 2. Python execution methods

**Question:** How does calculation time differ between execution methods?

All methods run the Python calculation with **100 million steps** on `cn1`.

| Method | Execution |
|---|---|
| Direct | Native Python outside Slurm |
| `srun` | Native Python in a foreground Slurm task |
| `sbatch` | Native Python in a batch job using `srun` |
| Container | Python inside Apptainer through `srun` |

Scheduled runs request **one CPU and 256 MB RAM**. Direct execution runs without a Slurm resource allocation. The recorded native and container Python versions were **3.14.0** and **3.14.11**, respectively.

**Run on:** `cn1` · **User:** `researcher`

If you connect through Vagrant as `vagrant`, switch with `sudo su - researcher` first.

```bash
bash /shared/project/scripts/run_execution.sh
```

Run the [runner](../scripts/run_execution.sh) directly, outside an existing allocation. Do not launch it through `srun` or `sbatch`, because the direct case must run outside Slurm.

**Output:** Four warm-ups and **20 measured JSON files** under `results/python_execution/`, plus `environment.txt`.

## 3. OpenMP scaling

**Question:** How much faster is the calculation with two threads instead of one?

| Setting | Configuration |
|---|---|
| Program | [C/OpenMP π calculation](../scripts/pi_openmp.c) |
| Workload | 5 billion steps |
| Compilation | `gcc -O2 -fopenmp` |
| Compared | One CPU/thread and two CPUs/threads on `cn1` |

**Run on:** `ctl` · **User:** `researcher`

```bash
bash /shared/project/scripts/run_openmp.sh
```

The [runner](../scripts/run_openmp.sh) compiles the program on `cn1`, then submits the [OpenMP batch job](../jobs/openmp.sh). Both configurations use the same executable and workload.

The job sets `OMP_NUM_THREADS` to the allocated CPU count and disables automatic thread-count adjustment with `OMP_DYNAMIC=FALSE`. The program records the actual number of threads used. Both threads run on the same compute node.

**Output:** Two warm-ups and **10 measured single-row CSV files** under `results/openmp/`, plus `compiler.txt`.

## 4. Generate one summary per experiment

After all three experiments finish, generate the reports.

**Run on:** `ctl` · **User:** `researcher`

```bash
python3 /shared/project/scripts/build_reports.py
```

The [report generator](../scripts/build_reports.py) checks all **40 measurements** for the expected configurations and filenames, duplicate runs, workload sizes, OpenMP thread counts, plausible π estimates, and positive finite timings. It also checks that Python results report `cn1` as their hostname. Validation stops if a measurement is missing or invalid.

| Summary | Measured runs |
|---|---:|
| `reports/python_workload_summary.csv` | 10 |
| `reports/python_execution_summary.csv` | 20 |
| `reports/openmp_summary.csv` | 10 |

Supporting raw CSVs are saved under `reports/raw/`.

| Column | Meaning |
|---|---|
| `runs` | Number of measured runs per configuration |
| `median_seconds` | Main timing comparison |
| `mean_seconds` | Average calculation time |
| `min_seconds`, `max_seconds` | Observed timing range |
| `stdev_seconds` | Sample standard deviation |
| `speedup_vs_one_thread` | One-thread median divided by the current configuration's median |

In the raw CSVs, Python `threads=1` describes the sequential program; OpenMP thread counts are measured. OpenMP hostname fields are blank because the original program output did not record them.

See [recorded results](results.md) for the tables and answers to each experiment's question.
