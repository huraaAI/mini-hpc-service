"""Validate measurements and build one raw CSV and summary per experiment."""
import argparse
import csv
import json
import math
import statistics
from collections import defaultdict
from pathlib import Path

EXPERIMENTS = ("python_workload", "python_execution", "openmp")
RAW_COLUMNS = [
    "experiment", "method", "steps", "threads", "run", "hostname",
    "pi", "calculation_seconds", "source",
]
SUMMARY_COLUMNS = [
    "method", "steps", "threads", "runs", "median_seconds", "mean_seconds",
    "min_seconds", "max_seconds", "stdev_seconds", "speedup_vs_one_thread",
]


def specifications():
    for steps in (20_000_000, 100_000_000):
        for run in range(1, 6):
            yield ("python_workload", "sbatch", steps, 1, run,
                   f"steps-{steps}-run-{run}.json")
    for method in ("direct", "srun", "sbatch", "container"):
        for run in range(1, 6):
            yield ("python_execution", method, 100_000_000, 1, run,
                   f"{method}-run-{run}.json")
    for threads in (1, 2):
        for run in range(1, 6):
            yield ("openmp", "openmp", 5_000_000_000, threads, run,
                   f"threads-{threads}-run-{run}.csv")


def load_results(base):
    rows = []
    expected = defaultdict(set)
    for experiment, method, steps, threads, run, filename in specifications():
        expected[experiment].add(filename)
        path = base / "results" / experiment / "measured" / filename
        if path.suffix == ".json":
            data = json.loads(path.read_text())
        else:
            with path.open(newline="") as file:
                records = list(csv.DictReader(file))
            if len(records) != 1:
                raise ValueError(f"Expected one data row: {path}")
            data = records[0]
        if int(data["steps"]) != steps:
            raise ValueError(f"Wrong workload: {path}")
        if experiment == "openmp" and int(data["threads"]) != threads:
            raise ValueError(f"Wrong thread count: {path}")
        rows.append(dict(
            experiment=experiment, method=method, steps=steps, threads=threads,
            run=run, hostname=data.get("hostname", ""), pi=data["pi"],
            calculation_seconds=data["elapsed_seconds"],
            source=str(path.relative_to(base)),
        ))
    for experiment, names in expected.items():
        directory = base / "results" / experiment / "measured"
        actual = {p.name for p in directory.iterdir() if p.is_file()}
        if actual != names:
            raise ValueError(f"Unexpected/missing measured files in {directory}")
    return rows


def load_raw(directory):
    rows = []
    for experiment in EXPERIMENTS:
        with (directory / f"{experiment}_runs.csv").open(newline="") as file:
            records = list(csv.DictReader(file))
        if any(row["experiment"] != experiment for row in records):
            raise ValueError(f"Wrong experiment in {experiment}_runs.csv")
        rows.extend(records)
    return rows


def validate(rows):
    expected = {spec[:5] for spec in specifications()}
    seen = set()
    for row in rows:
        for key in ("steps", "threads", "run"):
            row[key] = int(row[key])
        row["pi"] = float(row["pi"])
        row["calculation_seconds"] = float(row["calculation_seconds"])
        identity = tuple(row[k] for k in
                         ("experiment", "method", "steps", "threads", "run"))
        if identity not in expected or identity in seen:
            raise ValueError(f"Unexpected or duplicate result: {identity}")
        seen.add(identity)
        elapsed = row["calculation_seconds"]
        if not math.isfinite(elapsed) or elapsed <= 0:
            raise ValueError(f"Invalid runtime: {identity}")
        if not math.isfinite(row["pi"]) or abs(row["pi"] - math.pi) > 1e-8:
            raise ValueError(f"Invalid pi estimate: {identity}")
        if row["experiment"] != "openmp" and row["hostname"] != "cn1":
            raise ValueError(f"Unexpected compute hostname: {identity}")
    if seen != expected:
        raise ValueError(f"Missing measured configurations: {sorted(expected - seen)}")
    return rows


def write_reports(rows, output):
    raw = output / "raw"
    raw.mkdir(parents=True, exist_ok=True)
    for experiment in EXPERIMENTS:
        selected = [row for row in rows if row["experiment"] == experiment]
        with (raw / f"{experiment}_runs.csv").open("w", newline="") as file:
            writer = csv.DictWriter(file, fieldnames=RAW_COLUMNS)
            writer.writeheader()
            writer.writerows(selected)
        groups = defaultdict(list)
        for row in selected:
            groups[(row["method"], row["steps"], row["threads"])].append(
                row["calculation_seconds"])
        baseline = (statistics.median(groups[("openmp", 5_000_000_000, 1)])
                    if experiment == "openmp" else None)
        with (output / f"{experiment}_summary.csv").open("w", newline="") as file:
            writer = csv.DictWriter(file, fieldnames=SUMMARY_COLUMNS)
            writer.writeheader()
            for (method, steps, threads), times in sorted(groups.items()):
                median = statistics.median(times)
                writer.writerow(dict(
                    method=method, steps=steps, threads=threads, runs=len(times),
                    median_seconds=f"{median:.6f}",
                    mean_seconds=f"{statistics.mean(times):.6f}",
                    min_seconds=f"{min(times):.6f}",
                    max_seconds=f"{max(times):.6f}",
                    stdev_seconds=f"{statistics.stdev(times):.6f}",
                    speedup_vs_one_thread=(f"{baseline / median:.3f}"
                                           if baseline is not None else ""),
                ))
        print(f"Saved {experiment}_summary.csv ({len(selected)} measured runs)")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", type=Path, default=Path("/shared/project"),
                        help="Deployment root containing results/ (default: /shared/project)")
    parser.add_argument("--from-raw", type=Path,
                        help="Regenerate from the three *_runs.csv files instead of job files")
    parser.add_argument("--output", type=Path,
                        help="Output directory (default: BASE/reports)")
    args = parser.parse_args()
    output = (args.output or args.base / "reports").resolve()
    if args.from_raw and (output / "raw").resolve() == args.from_raw.resolve():
        parser.error("Choose a different output directory to preserve input evidence")
    try:
        rows = validate(load_raw(args.from_raw) if args.from_raw else load_results(args.base))
        write_reports(rows, output)
    except (OSError, ValueError, KeyError) as exc:
        parser.exit(1, f"Report generation failed: {exc}\n")
    print(f"Validated {len(rows)} measured results. Reports: {output}")


if __name__ == "__main__":
    main()
