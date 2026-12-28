#!/bin/bash
#SBATCH --job-name=pi-container
#SBATCH --account=research
#SBATCH --partition=debug
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=256M
#SBATCH --time=00:02:00
#SBATCH --chdir=/shared/project
#SBATCH --output=/shared/project/results/container-%j.out

set -euo pipefail

srun apptainer exec --cleanenv \
  --bind /shared/project:/shared/project \
  /shared/project/containers/python314.sif \
  python /shared/project/scripts/calculate_pi.py \
  --steps 5000000 \
  --output "/shared/project/results/pi-container-${SLURM_JOB_ID}.json"
