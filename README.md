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

## ✅ Requirements

| | You need |
| --- | --- |
| Computer | 64-bit Intel or AMD processor with virtualization turned on in the BIOS/UEFI (Apple Silicon is not supported) |
| Memory | 8 GB minimum, with about 5 GB free for the VMs |
| Disk | About 25 GB free |
| Software | [VirtualBox 7](https://www.virtualbox.org/wiki/Downloads), [Vagrant](https://developer.hashicorp.com/vagrant/install) and [Git](https://git-scm.com/downloads) |
| Internet | For the first build |

| Component | Responsibility |
|---|---|
| `ctl` · `192.168.56.10` | Login/submission, `slurmctld`, `slurmdbd`, MariaDB, NFS server |
| `cn1` · `192.168.56.11` | `slurmd`, Python calculations, OpenMP threads, Apptainer |
| Munge on both VMs | Authenticate Slurm messages |
| `researcher` / Slurm account `research` | Primary workload and benchmark user |
| `researcher2` / Slurm account `research` | Additional regular user; matching UID/GID 2001 on both nodes ([setup](docs/setup.md#13-add-researcher2)) |

Files under `/shared/project` live on **ctl**, including files written from cn1. The two VMs' local home directories are not shared.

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

## 📈 Results

Five measured runs per configuration; the table uses **median calculation time**.

| Experiment | Comparison | Observation |
|---|---|---|
| Python workload | 20 million → 100 million steps | 1.730149 s → 8.574395 s; 5× the work took about 4.96× the time |
| Python execution | Direct / srun / sbatch / container, 100 million steps | 8.584177 / 8.445160 / 8.738076 / 9.194137 s |
| OpenMP scaling | One → two threads, 5 billion steps | 3.757261 s → 1.922785 s; **1.954× speedup** |

These are observations from one VM-based lab, not universal performance claims. Python timing covers the calculation only: it excludes queueing and launch overhead. Native Python was **3.14.0** and container Python **3.14.11**, so the execution comparison cannot isolate containerization overhead. [Read the methodology and limitations](docs/results.md).

## Requirements

- A host with capacity for two Linux VMs; original host: Apple Silicon Mac.
- VMware Fusion, Vagrant, VMware provider plugin, and VMware Utility.
- Two ARM64 Fedora VMs, each with 2 vCPUs and 2 GiB RAM.
- Internet access during package/image installation and a private network between VMs.
- Matching Slurm installations, Munge, MariaDB, NFS, GCC/OpenMP, and Apptainer.

The [Vagrantfile](Vagrantfile) pins the original ARM64 box version. Other hosts/providers need an adapted image and configuration. [Setup details](docs/setup.md#1-prerequisites-and-vms).

## Repository map

| Path | Contents |
|---|---|
| [scripts/](scripts/) | Calculation sources, experiment runners, and report generator |
| [jobs/](jobs/) | Native Python, OpenMP, and container batch jobs |
| [config/](config/) | Recorded Slurm/NFS settings and a clearly labeled cgroup example |
| [reports/](reports/) | Three separate summaries, raw CSV evidence, and environment records |
| [docs/](docs/) | Build, usage, experiment, and results guides |

There is one canonical copy of each program. Guides link to code instead of repeating it. Generated job files, compiled binaries, VM state, credentials, and container images are excluded.

## Scope and reproducibility

The submitted workloads ran successfully on the original cluster. Repository paths were normalized to `/shared/project`; documentation and offline reporting were subsequently prepared for publication. The full fresh-build path has not been rerun on a new VM pair. The original `cgroup.conf`, exact RPM artifacts, and image digest were not supplied; the setup guide identifies these gaps and provides adaptation/check points rather than claiming a bit-for-bit rebuild.

Run the direct-execution benchmark only on an authorized, otherwise idle lab node. Use Slurm for normal researcher workloads. This is a teaching cluster, not a hardened multi-tenant production service.
