#!/bin/bash
set -euo pipefail

BASE=/shared/project
RESULTS="$BASE/results/python_workload"

# The runner submits its own jobs; do not nest it in another allocation.
if [ -n "${SLURM_JOB_ID:-}" ]; then
    echo "Run this outside an existing Slurm allocation."
    exit 1
fi

QUEUE=$(squeue --noheader)
if [ -n "$QUEUE" ]; then
    echo "Wait until the cluster queue is empty."
    exit 1
fi

# Prevent accidentally overwriting an earlier experiment.
if [ -e "$RESULTS" ]; then
    echo "Results directory already exists: $RESULTS"
    echo "Archive it before intentionally repeating this experiment."
    exit 1
fi

mkdir -p "$RESULTS"/{warmup,measured,logs}

# Warm up both workload sizes.
for STEPS in 20000000 100000000; do
    echo "Warm-up: $STEPS steps"

    sbatch --wait \
      --output="$RESULTS/logs/warmup-${STEPS}-%j.out" \
      "$BASE/jobs/python_native.sh" \
      "$STEPS" "$RESULTS/warmup/steps-${STEPS}.json"
done

# Alternate workload order between repetitions.
for RUN in 1 2 3 4 5; do
    if (( RUN % 2 == 1 )); then
        SIZES=(20000000 100000000)
    else
        SIZES=(100000000 20000000)
    fi

    for STEPS in "${SIZES[@]}"; do
        echo "Measured run $RUN: $STEPS steps"

        sbatch --wait \
          --output="$RESULTS/logs/steps-${STEPS}-run-${RUN}-%j.out" \
          "$BASE/jobs/python_native.sh" \
          "$STEPS" \
          "$RESULTS/measured/steps-${STEPS}-run-${RUN}.json"
    done
done

echo "Experiment complete: 10 measured results saved."
