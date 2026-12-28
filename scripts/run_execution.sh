#!/bin/bash
set -euo pipefail

BASE=/shared/project
RESULTS="$BASE/results/python_execution"
PROGRAM="$BASE/scripts/calculate_pi.py"
IMAGE=/shared/project/containers/python314.sif
STEPS=100000000

# Direct execution must also happen on the compute node.
if [ "$(hostname -s)" != "cn1" ]; then
    echo "Run this script on cn1."
    exit 1
fi

# The runner must not be inside an existing Slurm allocation.
if [ -n "${SLURM_JOB_ID:-}" ]; then
    echo "Leave your Slurm allocation before running this script."
    exit 1
fi

# Start only when the cluster queue is empty.
QUEUE=$(squeue --noheader)
if [ -n "$QUEUE" ]; then
    echo "Other jobs are queued or running. Wait until the queue is empty."
    exit 1
fi

if [ -e "$RESULTS" ]; then
    echo "Results directory already exists: $RESULTS"
    echo "Archive it before intentionally repeating the experiment."
    exit 1
fi

test -f "$PROGRAM"
test -f "$IMAGE"

mkdir -p "$RESULTS"/{warmup,measured,logs}

# Record the software environments.
{
    echo "Native:"
    python3 --version

    echo "Container:"
    apptainer exec --cleanenv "$IMAGE" python --version

    echo "Host:"
    hostname
} > "$RESULTS/environment.txt"

SLURM_OPTIONS=(
    --account=research
    --partition=debug
    --ntasks=1
    --cpus-per-task=1
    --mem=256M
    --time=00:05:00
    --chdir="$BASE"
)

run_case() {
    local METHOD="$1"
    local PHASE="$2"
    local RUN="$3"

    local OUTPUT="$RESULTS/$PHASE/${METHOD}-run-${RUN}.json"
    local LOG="$RESULTS/logs/${PHASE}-${METHOD}-run-${RUN}.out"

    echo "$PHASE | $METHOD | run $RUN"

    case "$METHOD" in
        direct)
            python3 "$PROGRAM" \
                --steps "$STEPS" \
                --output "$OUTPUT" > "$LOG" 2>&1
            ;;

        srun)
            srun "${SLURM_OPTIONS[@]}" \
                python3 "$PROGRAM" \
                --steps "$STEPS" \
                --output "$OUTPUT" > "$LOG" 2>&1
            ;;

        sbatch)
            sbatch --wait \
                --output="$LOG" \
                "$BASE/jobs/python_native.sh" \
                "$STEPS" "$OUTPUT"
            ;;

        container)
            srun "${SLURM_OPTIONS[@]}" \
                apptainer exec --cleanenv \
                --bind /shared/project:/shared/project \
                --pwd "$BASE" \
                "$IMAGE" \
                python "$PROGRAM" \
                --steps "$STEPS" \
                --output "$OUTPUT" > "$LOG" 2>&1
            ;;
    esac

    test -s "$OUTPUT"
}

METHODS=(direct srun sbatch container)

# One warm-up per method.
for METHOD in "${METHODS[@]}"; do
    run_case "$METHOD" warmup 0
done

# Rotate the starting method between repetitions.
for RUN in 1 2 3 4 5; do
    for OFFSET in 0 1 2 3; do
        INDEX=$(( (RUN - 1 + OFFSET) % 4 ))
        run_case "${METHODS[$INDEX]}" measured "$RUN"
    done
done

echo "Experiment complete: 20 measured results saved."
