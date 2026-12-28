#!/bin/bash
set -euo pipefail

BASE=/shared/project
RESULTS="$BASE/results/openmp"

if [ -n "${SLURM_JOB_ID:-}" ]; then
    echo "Run this outside an existing Slurm allocation."
    exit 1
fi

QUEUE=$(squeue --noheader)
if [ -n "$QUEUE" ]; then
    echo "Wait until the cluster queue is empty."
    exit 1
fi

if [ -e "$RESULTS" ]; then
    echo "Results directory already exists: $RESULTS"
    echo "Archive it before intentionally repeating the experiment."
    exit 1
fi

mkdir -p "$RESULTS"/{warmup,measured,logs}

echo "Compiling on the compute node..."

srun --account=research --partition=debug \
    --ntasks=1 --cpus-per-task=1 \
    --mem=512M --time=00:05:00 \
    --chdir="$BASE" \
    gcc -O2 -fopenmp \
    "$BASE/scripts/pi_openmp.c" \
    -o "$BASE/scripts/pi_openmp"

srun --account=research --partition=debug \
    --ntasks=1 --cpus-per-task=1 \
    --mem=256M --time=00:02:00 \
    --chdir="$BASE" \
    gcc --version > "$RESULTS/compiler.txt"

# One warm-up per thread count.
for THREADS in 1 2; do
    echo "Warm-up: $THREADS thread(s)"

    sbatch --wait \
        --cpus-per-task="$THREADS" \
        --output="$RESULTS/logs/warmup-${THREADS}-%j.out" \
        "$BASE/jobs/openmp.sh" \
        "$RESULTS/warmup/threads-${THREADS}.csv"
done

# Alternate the order between repetitions.
for RUN in 1 2 3 4 5; do
    if (( RUN % 2 == 1 )); then
        COUNTS=(1 2)
    else
        COUNTS=(2 1)
    fi

    for THREADS in "${COUNTS[@]}"; do
        echo "Measured run $RUN: $THREADS thread(s)"

        sbatch --wait \
            --cpus-per-task="$THREADS" \
            --output="$RESULTS/logs/threads-${THREADS}-run-${RUN}-%j.out" \
            "$BASE/jobs/openmp.sh" \
            "$RESULTS/measured/threads-${THREADS}-run-${RUN}.csv"
    done
done

echo "Experiment complete: 10 measured results saved."
