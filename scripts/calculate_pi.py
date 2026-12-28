import argparse
import json
import socket
import time
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--steps", type=int, default=1_000_000)
parser.add_argument("--output", type=Path, required=True)
args = parser.parse_args()

if args.steps <= 0:
    parser.error("--steps must be positive")

start = time.perf_counter()

width = 1.0 / args.steps
total = 0.0

for i in range(args.steps):
    x = (i + 0.5) * width
    total += 4.0 / (1.0 + x * x)

result = {
    "hostname": socket.gethostname(),
    "steps": args.steps,
    "pi": total * width,
    "elapsed_seconds": time.perf_counter() - start,
}

args.output.parent.mkdir(parents=True, exist_ok=True)
args.output.write_text(json.dumps(result, indent=2) + "\n")

print(json.dumps(result, indent=2))
