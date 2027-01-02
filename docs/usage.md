# Researcher guide

[← README](../README.md) · [Build the cluster](setup.md) · [Run the experiments](experiments.md)

These instructions assume [setup](setup.md) is complete and the repository is deployed at `/shared/project` on ctl and mounted at the same path on cn1.

## 1. Connect and switch accounts

**Mac**, from the directory containing the Vagrantfile:

```bash
vagrant ssh default
```

**ctl, as vagrant**:

```bash
sudo su - researcher
cd /shared/project
```

This guide applies to both `researcher` and `researcher2`. The examples use `researcher`; to use the second account, switch with `sudo su - researcher2` and replace the username in commands such as `squeue -u researcher`.

Both Linux users submit jobs under the Slurm account `research` and can write to `/shared/project` after [workspace permissions](setup.md#10-prepare-the-project-workspace) are configured. Neither needs sudo privileges. Use distinct output filenames for each user's runs, and run performance experiments sequentially.

## 2. Check resources

**ctl, as researcher**:

```bash
sinfo -N -l
squeue -u researcher
```

`sinfo` describes partitions/nodes; `squeue` lists active/pending jobs. `sacct` provides completed history.

## 3. Submit a Python batch job

The [native job](../jobs/python_native.sh) takes a step count and an absolute JSON output path:

```bash
mkdir -p /shared/project/results/manual
sbatch --output=/shared/project/results/manual/python-%j.out \
  /shared/project/jobs/python_native.sh \
  100000000 /shared/project/results/manual/python.json
```

Record the returned job ID. Use a different JSON filename for each manual submission to avoid overwriting it.

```bash
squeue -u researcher
sacct -j JOBID --format=JobID,JobName,State,ExitCode,Elapsed
cat /shared/project/results/manual/python.json
cat /shared/project/results/manual/python-JOBID.out
```

Replace `JOBID` with the actual number. Expected completion: `COMPLETED`, `0:0`. The JSON hostname should be `cn1`, and π should be close to 3.14159.

- `.out` captures the running job's printed output and, by default, errors.
- `.json` is explicitly written by Python and holds structured numerical data.
- Running `sbatch` on ctl submits the job; the batch script executes on cn1.
- `--mem` requests memory; it does not specify the program's actual measured usage.

## 4. Open an interactive allocation

**ctl, as researcher**:

```bash
srun --account=research --partition=debug --nodes=1 --ntasks=1 \
  --cpus-per-task=1 --mem=256M --time=00:05:00 \
  --chdir=/shared/project --pty bash
```

Inside the allocated shell:

```bash
hostname
echo "$SLURM_JOB_ID"
python3 /shared/project/scripts/calculate_pi.py --steps 1000000 \
  --output "/shared/project/results/manual/interactive-${SLURM_JOB_ID}.json"
exit
```

The five-minute limit was explicitly requested. The shell ends when you exit or the time limit is reached. Plain `python3` runs on the machine where it is typed; inside this shell that machine is cn1.

## 5. Run a container job

The [container job](../jobs/pi_container.sh) uses `containers/python314.sif`, prepared during setup:

```bash
sbatch /shared/project/jobs/pi_container.sh
sacct -j JOBID --format=JobID,State,ExitCode
cat /shared/project/results/container-JOBID.out
cat /shared/project/results/pi-container-JOBID.json
```

Apptainer supplies Python; Slurm supplies resources; NFS supplies the code and persistent results. The bind `HOST_PATH:CONTAINER_PATH` exposes the original shared directory without copying it into the image.

`srun` inside the batch script creates an application step within the existing allocation, not another independent job. Accounting may show `.batch` and `.0` rows.

## 6. Run OpenMP

Use the [OpenMP experiment runner](../scripts/run_openmp.sh) to compile and collect comparable one-/two-thread runs. See [experiments](experiments.md). Merely requesting two CPUs for the sequential Python program does not parallelize it.

## 7. Cancel a job

```bash
scancel JOBID
```

## 8. Finish the session

`exit` returns to the parent shell. If the shell was started with `sudo su - researcher`, it returns to vagrant. `su - USER` loads a login environment; `su USER` may preserve the previous working directory.

The standalone container job and manual Python job are demonstrations. They do not contribute to the controlled benchmark summaries.
