#!/bin/bash
#SBATCH --job-name=python-benchmark
#SBATCH --account=research
#SBATCH --partition=debug
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --mem=256M
#SBATCH --time=00:05:00
#SBATCH --chdir=/shared/project

set -euo pipefail

STEPS="$1"
OUTPUT="$2"

srun python3 \
  /shared/project/scripts/calculate_pi.py \
  --steps "$STEPS" \
  --output "$OUTPUT"
