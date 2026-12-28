## 💻 Mini HPC Cluster

![Fedora](https://img.shields.io/badge/Fedora-43-51A2DA?logo=fedora&logoColor=white)
![Slurm](https://img.shields.io/badge/Slurm-26.11.1-1f6feb)
![VMware Fusion](https://img.shields.io/badge/VMware-Fusion-607078?logo=vmware&logoColor=white)
![Vagrant](https://img.shields.io/badge/Vagrant-1868F2?logo=vagrant&logoColor=white)
![NFS](https://img.shields.io/badge/NFS-Shared_storage-607D8B)
![Munge](https://img.shields.io/badge/Munge-Authentication-6A5ACD)
![MariaDB](https://img.shields.io/badge/MariaDB-003545?logo=mariadb&logoColor=white)
![Python](https://img.shields.io/badge/Python-3-3776AB?logo=python&logoColor=white)
![OpenMP](https://img.shields.io/badge/C-OpenMP-A8B9CC?logo=c&logoColor=white)
![Apptainer](https://img.shields.io/badge/Apptainer-2C7BB6)

A lightweight HPC service built with Fedora Linux, Slurm, NFS, OpenMP, and Apptainer for researchers to execute computational workloads, benchmark performance, and evaluate parallel and containerized execution.

[Build the cluster](docs/setup.md) · [Run jobs](docs/usage.md) · [Explore the experiments](docs/experiments.md) · [View results](docs/results.md)

## 📌 Summary

A small research team needs a place to submit jobs, monitor them and collect the results. On this cluster, a researcher can:

- log in to the controller over SSH
- submit batch jobs and open interactive sessions through SLURM
- run Python, parallel C (OpenMP) and containerized programs
- find the output in a shared folder that both nodes see
- turn the measured run times into CSV reports with one script

## 🧱 Architecture

```mermaid
flowchart TB
    user["Researcher's laptop"]
    subgraph net["Private network 192.168.56.0/24"]
        subgraph ctl["ctl - controller - 192.168.56.10"]
            slurmctld["slurmctld: schedules jobs"]
            slurmdbd["slurmdbd: job accounting"]
            db[("MariaDB")]
            nfs[("NFS server: /shared/project")]
        end
        subgraph cn1["cn1 - compute node - 192.168.56.11"]
            slurmd["slurmd: starts jobs"]
            jobs["Python, OpenMP and Apptainer jobs"]
        end
    end
    user -->|SSH| ctl
    slurmctld -->|sends jobs| slurmd
    slurmd --> jobs
    slurmctld --> slurmdbd
    slurmdbd --> db
    jobs -->|results over NFS| nfs
```


| Component | Responsibility |
|---|---|
| `ctl` · `192.168.56.10` | Login/submission, `slurmctld`, `slurmdbd`, MariaDB, NFS server |
| `cn1` · `192.168.56.11` | `slurmd`, Python calculations, OpenMP threads, Apptainer |
| Munge on both VMs | Authenticate Slurm messages |
| Researchers 1 & 2 (Cluster Users) | Submit and run jobs under the Slurm account research, perform benchmarking, and analyze results. |


'/shared/project' is hosted on ctl and shared with cn1 through NFS, providing a common workspace for job scripts and results. Home directories remain local to each node.


## 🧰 Tech stack

| Tool | What it does here |
| --- | --- |
| Fedora Linux 43 (ARM64) | Operating system on both nodes |
| VMware Fusion and Vagrant | Create and configure the controller and compute VMs |
| Slurm 26.11.1 | Schedule jobs, allocate resources, and manage batch and interactive execution |
| Munge | Authenticate Slurm communication between nodes |
| MariaDB and slurmdbd | Store job accounting records and history queried with `sacct` |
| NFS | Share `/shared/project` from `ctl` to `cn1` |
| Python 3 | Run the π calculation, validate measurements, and generate CSV reports |
| C, GCC, and OpenMP | Compile and run the parallel calculation for thread-scaling benchmarks |
| Apptainer | Execute the Python workload in a container |
| Bash | Automate job submission and repeated benchmark runs |


## 📖 Documentation

- [Cluster setup](docs/setup.md) — Installation and configuration.
- [User guide](docs/usage.md) — Job submission, monitoring, and results collection.
- [Benchmarks](docs/experiments.md) — Experiment design and execution.
- [Results](docs/results.md) — Performance findings and limitations.

## 📊 Experiments

Three benchmarks use a numerical π calculation to evaluate workload scaling, execution methods, and parallel performance.

| Experiment | Objective | Configurations | Calculation steps |
|---|---|---|---|
| **Workload scaling** | Measure how execution time changes as workload increases | Python with two workload sizes | 20 million and 100 million |
| **Execution comparison** | Compare calculation time across execution methods | Direct execution on `cn1`, `srun`, `sbatch`, and Apptainer through `srun` | 100 million |
| **Parallel scaling** | Measure the speedup from additional OpenMP threads | C/OpenMP with 1 and 2 threads | 5 billion |

Each configuration includes **one warm-up run and five measured runs**, producing **40 measured results**. Runs execute sequentially to reduce competition for CPU resources.

**Run the benchmarks**

Run each script separately, allowing it to finish before starting the next:

```bash
bash /shared/project/scripts/run_workload.sh
bash /shared/project/scripts/run_execution.sh
bash /shared/project/scripts/run_openmp.sh
```

The execution comparison script must run on `cn1`, outside an existing Slurm allocation.

**Generate the reports**

```bash
python3 /shared/project/scripts/build_reports.py
```

The reporting script validates the measurements and generates:

| Output | Contents |
|---|---|
| `reports/python_workload_summary.csv` | Workload scaling results |
| `reports/python_execution_summary.csv` | Execution method comparison |
| `reports/openmp_summary.csv` | Parallel scaling results and speedup |
| `reports/raw/` | All 40 measured observations |

**Timing scope:** Measurements cover calculation time and exclude queueing and launch overhead. Native and container workloads use different Python builds, so their timing difference cannot be attributed solely to containerization.

See the [experiment guide](docs/experiments.md) for the complete procedure.

## 📈 Results

All times are **median calculation times from five measured runs** per configuration.

### Experiment 1 — Workload scaling

**Question:** How does calculation time change when the workload increases?

| Python workload | Median time (s) |
|---|---|
| 20 million steps | 1.730149 |
| 100 million steps | 8.574395 |

**Answer:** Increasing the workload by **5×** increased calculation time by approximately **4.96×**, showing nearly proportional growth over the two tested workload sizes.

### Experiment 2 — Execution comparison

**Question:** How does calculation time differ between direct, Slurm-managed, and containerized execution?

All configurations use 100 million steps on `cn1`.

| Execution method | Median time (s) |
|---|---|
| Direct execution | 8.584177 |
| Slurm `srun` | 8.445160 |
| Slurm `sbatch` | 8.738076 |
| Apptainer through `srun` | 9.194137 |

**Answer:** Native execution methods produced similar calculation times (**8.45–8.74 s**). The containerized run took approximately **7.1% longer than direct execution**. This difference cannot be attributed solely to containerization because native Python was **3.14.0** and container Python was **3.14.11**. These timings exclude queueing and launch overhead, so they do not measure total job turnaround time.

### Experiment 3 — Parallel scaling

**Question:** How much faster is the OpenMP calculation with two threads instead of one?

Both configurations use 5 billion steps.

| OpenMP threads | Median time (s) | Speedup |
|---|---|---|
| 1 | 3.757261 | 1.000× |
| 2 | 1.922785 | 1.954× |

**Answer:** Two threads achieved a **1.954× speedup**, reducing calculation time by approximately **48.8%**. This is close to the ideal 2× speedup for the tested workload on the two-vCPU compute node.

These findings describe this lab environment. See [methodology and limitations](docs/results.md) for the full context.

## ✅ Requirements

- A host with capacity for two Linux VMs.
- VMware Fusion, Vagrant, VMware provider plugin, and VMware Utility.
- Two ARM64 Fedora VMs, each with 2 vCPUs and 2 GiB RAM.
- Internet access during package/image installation and a private network between VMs.
- Matching Slurm installations, Munge, MariaDB, NFS, GCC/OpenMP, and Apptainer.

## 🗂️ Project structure

```text
mini-hpc-service/
├── README.md                          Project overview
├── Vagrantfile                        Defines both VMs: addresses, CPUs, memory
├── .gitignore                         Files that stay out of the repository
├── config/
│   ├── slurm.conf                     Main Slurm configuration
│   ├── exports                        NFS share on ctl
│   └── cn1-nfs-mount.txt              NFS mount line for cn1's /etc/fstab
├── jobs/
│   ├── python_native.sh               Slurm batch job for one native Python calculation
│   ├── openmp.sh                      Slurm batch job for one OpenMP calculation
│   └── pi_container.sh                Slurm batch job for one containerized Python calculation
├── scripts/
│   ├── calculate_pi.py                Pi in Python
│   ├── pi_openmp.c                    Pi in C with OpenMP
│   ├── run_workload.sh                Automates Experiment 1: workload sizes and repeated jobs
│   ├── run_execution.sh               Automates Experiment 2: four execution methods
│   ├── run_openmp.sh                  Automates Experiment 3: compilation and thread-scaling runs
│   └── build_reports.py               Checks the results and builds the reports
├── reports/
│   ├── python_workload_summary.csv    Experiment 1 summary
│   ├── python_execution_summary.csv   Experiment 2 summary
│   ├── openmp_summary.csv             Experiment 3 summary
│   ├── python-environment.txt         Python versions used
│   ├── openmp-compiler.txt            Compiler version used
│   └── raw/                           All 40 individual measurements
└── docs/
    ├── setup.md                       How to build the cluster
    ├── usage.md                       How to submit and follow jobs
    ├── experiments.md                 How the experiments were run
    └── results.md                     Results and limitations
```

**`jobs/` and `scripts/` serve different purposes:**

| Folder | Purpose | Example |
|---|---|---|
| `jobs/` | Slurm batch scripts that define resources, time limits, and the program for one job | `openmp.sh` runs one OpenMP calculation |
| `scripts/` | Calculation programs and automation that coordinate benchmark runs and process results | `run_openmp.sh` compiles the program and submits repeated jobs with different thread counts |

For example, `scripts/run_openmp.sh` submits `jobs/openmp.sh` repeatedly to test one and two threads, with warm-up and measured runs. This separation keeps individual jobs reusable and experiments repeatable.
