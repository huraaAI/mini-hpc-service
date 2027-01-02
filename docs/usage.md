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

On `ctl`, as a researcher, submit the [Python job](../jobs/python_native.sh) with 100 million steps:

```bash
sbatch --output=/shared/project/results/python-%j.out \
  /shared/project/jobs/python_native.sh \
  100000000 "/shared/project/results/python-${USER}.json"
```

Record the returned job ID. Replace `JOBID` below with that number:

```bash
squeue -u "$USER"
sacct -j JOBID --format=JobID,JobName,State,ExitCode,Elapsed
```

After the job finishes, read its results:

```bash
cat "/shared/project/results/python-${USER}.json"
cat /shared/project/results/python-JOBID.out
```

Expected: state `COMPLETED`, exit code `0:0`, hostname `cn1`, and π close to 3.14159. The `.out` file contains job messages; the `.json` file contains calculation results.

Use a different JSON filename when submitting another job to preserve previous results.

## 4. Run an interactive job

On `ctl`, as a researcher, request an interactive shell on the compute node:

```bash
srun --account=research --partition=debug --nodes=1 --ntasks=1 \
  --cpus-per-task=1 --mem=256M --time=00:05:00 \
  --chdir=/shared/project --pty bash
```

Inside the shell, check the node and job ID, then run the Python program:

```bash
hostname
echo "$SLURM_JOB_ID"
mkdir -p /shared/project/results/manual
python3 /shared/project/scripts/calculate_pi.py --steps 1000000 \
  --output "/shared/project/results/manual/interactive-${SLURM_JOB_ID}.json"
exit
```

The program runs on `cn1` and saves its result in shared storage. Run `exit` to return to `ctl`; the session also ends when its five-minute limit is reached.

## 5. Run a container job

Submit the [container job](../jobs/pi_container.sh), which uses the Apptainer image prepared during setup:

```bash
sbatch /shared/project/jobs/pi_container.sh
```

Replace `JOBID` with the returned job ID. After the job finishes, check its status and results:

```bash
sacct -j JOBID --format=JobID,State,ExitCode
cat /shared/project/results/container-JOBID.out
cat /shared/project/results/pi-container-JOBID.json
```

The job runs Python inside Apptainer on `cn1` and saves its results in `/shared/project/results`.

## 6. Run OpenMP

Run the OpenMP experiment to compare one and two threads:

```bash
bash /shared/project/scripts/run_openmp.sh
```

## 7. Cancel a job

```bash
scancel JOBID
```

## 8. Finish the session

Run `exit` to leave the researcher session and return to vagrant.
