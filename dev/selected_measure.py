"""Remeasure a slice of bundled DPS gear under one hit rank without changing addon data."""
import argparse
import json
import math
import os
from pathlib import Path
import subprocess
import time

from role_benchmarks import measure
from self_buffs import DPS_ITERATIONS, MEASUREMENT_PROFILE
from talent_profiles import DPS_RANK_LIMITS, UPSTREAM_REVISION, talents_for, validate_profiles


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path)
    parser.add_argument("helper", type=Path)
    parser.add_argument("role", choices=DPS_RANK_LIMITS)
    parser.add_argument("rank", type=int)
    parser.add_argument("--start", type=int, default=1)
    parser.add_argument("--count", type=int, default=2)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--lua", default="lua5.1")
    args = parser.parse_args()
    if not 0 <= args.rank <= DPS_RANK_LIMITS[args.role]:
        parser.error(f"{args.role} supports hit rank 0–{DPS_RANK_LIMITS[args.role]}")
    if args.start < 1 or not 1 <= args.count <= 32:
        parser.error("start must be positive and count must be 1–32")

    upstream = args.upstream.resolve()
    helper = args.helper.resolve()
    revision = subprocess.check_output(["git", "-C", upstream, "rev-parse", "HEAD"], text=True).strip()
    if revision != UPSTREAM_REVISION:
        raise ValueError(f'{MEASUREMENT_PROFILE} requires WoWSims {UPSTREAM_REVISION}, received {revision}')
    validate_profiles()
    rows = subprocess.check_output(
        [args.lua, "dev/selected_sets.lua", args.role, str(args.start), str(args.count)], text=True,
    ).splitlines()
    gears = [tuple(map(int, row.split(","))) for row in rows]
    if len(gears) != args.count or any(len(gear) != 17 for gear in gears):
        raise ValueError("Incomplete gear set")

    stats_path = os.environ.get("BISFIT_SIM_STATS")
    stats_file = Path(stats_path) if stats_path else None
    stats_offset = stats_file.stat().st_size if stats_file and stats_file.exists() else 0
    started = time.monotonic()
    if args.role in ("enhancement", "elemental"):
        request = [{"spec": args.role, "gear": gear} for gear in gears]
        output = subprocess.check_output(
            ["node", "dev/refresh.ts", upstream, helper, revision, "--rank-shard", str(args.rank)],
            input=json.dumps(request), text=True,
        )
        scores = [json.loads(line) for line in output.splitlines()]
    else:
        items = json.loads((upstream / "assets/database/db.json").read_text())["items"]
        valid = {item["id"] for item in items}
        missing = {item for gear in gears for item in gear if item and item not in valid}
        if missing:
            raise ValueError(f"Gear no longer present in upstream DB: {sorted(missing)}")
        measured = measure(upstream, helper, args.role, gears, DPS_ITERATIONS, rank=args.rank)
        scores = [(measured[gear]["dps"], measured[gear]["se"]) for gear in gears]

    if len(scores) != len(gears):
        raise ValueError("Incomplete simulation results")
    results = []
    for index, (gear, (dps, error)) in enumerate(zip(gears, scores), args.start):
        if not (math.isfinite(dps) and dps > 0 and math.isfinite(error) and error >= 0):
            raise ValueError(f"Invalid metrics for row {index}")
        results.append({"row": index, "gear": gear, "mean_dps": dps, "standard_error": error})

    record = {
        "upstream_revision": revision,
        "addon_revision": subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip(),
        "role": args.role,
        "hit_rank": args.rank,
        "talents": talents_for(args.role, args.rank),
        "measurement_profile": MEASUREMENT_PROFILE,
        "iterations": DPS_ITERATIONS,
        "measurement_seconds": round(time.monotonic() - started, 2),
        "sets": results,
    }
    if stats_file:
        with stats_file.open("rb") as stream:
            stream.seek(stats_offset)
            counts = [tuple(map(int, line.split())) for line in stream]
        hits = sum(hit for hit, _ in counts)
        misses = sum(miss for _, miss in counts)
        if hits + misses != len(gears):
            raise ValueError("Incomplete cache accounting")
        record.update(cache_hits=hits, cache_misses=misses)
        print(f"Reused {hits} sets · Newly measured {misses} sets")
    args.output.write_text(json.dumps(record, indent=2) + "\n")
    print(f"{args.role} · {MEASUREMENT_PROFILE} · hit rank {args.rank} · "
          f"{DPS_ITERATIONS} iterations · {record['measurement_seconds']} s")
    print(f"\nWoWSims `{revision}`\n\n| Bundled row | Mean DPS | Standard error |\n|---:|---:|---:|")
    for row in results:
        print(f"| {row['row']} | {row['mean_dps']:.2f} | {row['standard_error']:.2f} |")


if __name__ == "__main__":
    main()
