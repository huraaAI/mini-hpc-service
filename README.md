## 💻 Mini HPC Cluster

![SLURM](https://img.shields.io/badge/SLURM-26.05.6-1f6feb)
![Ubuntu](https://img.shields.io/badge/Ubuntu-24.04-E95420?logo=ubuntu&logoColor=white)
![Vagrant](https://img.shields.io/badge/Vagrant-VirtualBox-1868F2?logo=vagrant&logoColor=white)
![Python](https://img.shields.io/badge/Python-3-3776AB?logo=python&logoColor=white)
![OpenMP](https://img.shields.io/badge/C-OpenMP-A8B9CC?logo=c&logoColor=white)
![Apptainer](https://img.shields.io/badge/Apptainer-1.6.1-2C7BB6)

A two-VM HPC lab built with **Fedora, Slurm, NFS, OpenMP, and Apptainer**. A researcher logs in to the controller, submits a calculation, and collects results produced on the compute node.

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
| `researcher` / Slurm account `research` | Primary workload and benchmark user |
| `researcher2` / Slurm account `research` | Additional regular user; matching UID/GID 2001 on both nodes ([setup](docs/setup.md#13-add-researcher2)) |

Files under `/shared/project` live on **ctl**, including files written from cn1. The two VMs' local home directories are not shared.


## 🧰 Tech stack

| Tool | What it does here |
| --- | --- |
| VirtualBox and Vagrant | Create and set up the two virtual machines |
| Ubuntu 24.04 | Operating system on both nodes |
| SLURM 26.05.6 | Schedules and runs jobs, built from source |
| MUNGE | Proves to each node that a message came from the other |
| MariaDB and slurmdbd | Store the job history shown by `sacct` |
| NFS | Shares `/shared/project` from `ctl` to `cn1` |
| cgroups | Keep each job inside the cores and memory it asked for |
| Python 3 | Pi calculation and the report script |
| C and OpenMP | Parallel version of the calculation |
| Apptainer | Runs the Python version in a container |

## What this project demonstrates

- Batch and interactive Slurm execution with accounting history.
- Shared storage, matching user IDs, permissions, and persistent mounts.
- A Python π calculation with JSON output and CSV reporting.
- Three separate, repeatable performance experiments.
- A containerized calculation with explicit host-directory binding.

## 🚀 Getting started

| Your goal | Follow |
|---|---|
| Rebuild the environment | [Setup guide](docs/setup.md): prerequisites, VM creation, networking, authentication, accounting, storage, and deployment |
| Add another researcher | [researcher2 setup](docs/setup.md#13-add-researcher2) and [console job test](docs/usage.md#9-use-researcher2) |
| Use an existing cluster | [Researcher guide](docs/usage.md): submit, monitor, run interactively, and collect results |
| Repeat the benchmarks | [Experiment guide](docs/experiments.md): one warm-up and five measured runs per configuration |
| Inspect the submitted evidence | [Results and limitations](docs/results.md), [summary CSVs](reports/), and [40 individual measurements](reports/raw/) |
| Recalculate the summaries without VMs | Offline command below |

### Explore the results without a cluster

Requires Python 3.10+; no third-party Python packages, Slurm, or VMs are needed:

```bash
git clone https://github.com/huraaAI/mini-hpc-service.git
cd mini-hpc-service
python3 scripts/build_reports.py --from-raw reports/raw --output /tmp/mini-hpc-reports
```

This validates the 40 included measurements and regenerates three independent summaries. It does **not** rerun the workloads or alter the submitted evidence.

## 📊 Experiments

All programs calculate pi with the midpoint rule: they split the area under 4 / (1 + x²) between 0 and 1 into thin strips and add them up. More steps mean more work for the CPU.

| # | Question | What is compared | Steps |
| --- | --- | --- | --- |
| 1 | How does run time grow with the workload? | Two workload sizes, Python | 20 million and 100 million |
| 2 | Do SLURM or a container slow the calculation down? | Direct on `cn1`, `srun`, `sbatch`, container | 100 million |
| 3 | How much faster are two threads than one? | OpenMP with 1 and 2 threads | 5 billion |

Each case runs 5 times, 40 runs in total. Run them all and build the reports with:

```bash
bash /shared/project/jobs/run_experiments.sh
```

The runs go one at a time so they don't compete for the CPU. Allow 10 to 20 minutes. Then [`build_reports.py`](project/src/build_reports.py) checks that all 40 files are there and correct before it writes:

- `reports/python_workload_summary.csv`
- `reports/python_execution_summary.csv`
- `reports/openmp_summary.csv`
- `reports/raw/`, with every single run

Times cover the calculation only. They leave out queue time and container start-up. In experiment 2, the container uses its own Python build, so a small difference can come from Python and not from the container.

## 📈 Results

Median of 5 runs.

| Experiment | Case | Median seconds |
| --- | --- | --- |
| Workload | 20 million steps | 1.730149 s |
| Workload | 100 million steps | 8.574395 s |
| Execution | Direct | 8.584177 |
| Execution | `srun` | 8.445160 |
| Execution | `sbatch` | 8.738076 |
| Execution | Container | 9.194137 s |
| OpenMP | 1 thread | 3.757261 s |
| OpenMP | 2 threads | 1.922785 s |


## 📈 Results

Five measured runs per configuration; the table uses **median calculation time**.

| Experiment | Comparison | Observation |
|---|---|---|
| Python workload | 20 million → 100 million steps | 1.730149 s → 8.574395 s; 5× the work took about 4.96× the time |
| Python execution | Direct / srun / sbatch / container, 100 million steps | 8.584177 / 8.445160 / 8.738076 / 9.194137 s |
| OpenMP scaling | One → two threads, 5 billion steps | 3.757261 s → 1.922785 s; **1.954× speedup** |

These are observations from one VM-based lab, not universal performance claims. Python timing covers the calculation only: it excludes queueing and launch overhead. Native Python was **3.14.0** and container Python **3.14.11**, so the execution comparison cannot isolate containerization overhead. [Read the methodology and limitations](docs/results.md).

## ✅ Requirements

- A host with capacity for two Linux VMs; original host: Apple Silicon Mac.
- VMware Fusion, Vagrant, VMware provider plugin, and VMware Utility.
- Two ARM64 Fedora VMs, each with 2 vCPUs and 2 GiB RAM.
- Internet access during package/image installation and a private network between VMs.
- Matching Slurm installations, Munge, MariaDB, NFS, GCC/OpenMP, and Apptainer.

The [Vagrantfile](Vagrantfile) pins the original ARM64 box version. Other hosts/providers need an adapted image and configuration. [Setup details](docs/setup.md#1-prerequisites-and-vms).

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
│   ├── python_native.sh               Python job
│   ├── openmp.sh                      OpenMP job
│   └── pi_container.sh                Container job (Apptainer)
├── scripts/
│   ├── calculate_pi.py                Pi in Python
│   ├── pi_openmp.c                    Pi in C with OpenMP
│   ├── run_workload.sh                Experiment 1: workload size
│   ├── run_execution.sh               Experiment 2: direct, srun, sbatch, container
│   ├── run_openmp.sh                  Experiment 3: one and two threads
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
