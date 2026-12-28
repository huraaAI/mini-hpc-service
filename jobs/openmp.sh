#!/bin/bash
#SBATCH --job-name=openmp-benchmark
#SBATCH --account=research
#SBATCH --partition=debug
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --mem=256M
#SBATCH --time=00:05:00
#SBATCH --chdir=/shared/project

set -euo pipefail

OUTPUT="$1"

export OMP_NUM_THREADS="$SLURM_CPUS_PER_TASK"
export OMP_DYNAMIC=FALSE
export OMP_PLACES=cores
export OMP_PROC_BIND=close

srun /shared/project/scripts/pi_openmp \
    > "$OUTPUT"
