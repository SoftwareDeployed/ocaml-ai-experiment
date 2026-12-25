"""Rebuild a complete reconciliation comparison without calling an agent."""

import argparse
import json
import math
import os
from pathlib import Path
import random
import re
from statistics import median
import sys

import run


# The frozen 0586c31 runner predates session fingerprints. Its archived
# results remain replayable, but must not be reported as context-audited.
LEGACY_RUNNER = "959a902d11e551c1eccbc31832cb727b961884f66e25dc4967c4c9b342ab9fcb"


def validate(folder, record):
    """Check the entire manifest before running any submitted program."""
    legacy = record["runner_sha256"] == LEGACY_RUNNER
    if not legacy and run.digest((run.HERE / "run.py").read_bytes()) != record["runner_sha256"]:
        raise ValueError("runner hash mismatch; use the original benchmark checkout")
    for key, name in (("prompt", "prompt.md"), ("grader", "grade.py")):
        if run.digest((run.HERE / name).read_bytes()) != record[key + "_sha256"]:
            raise ValueError(f"{key} hash mismatch; use the original benchmark checkout")
    if run.snapshot(run.HERE / "starter") != record["starter"]:
        raise ValueError("starter files changed")

    pairs = record["pairs"]
    if not pairs:
        raise ValueError("no recorded pairs")
    sessions = set()
    prompt = (run.HERE / "prompt.md").read_text()
    # Mirror the frozen runner's seeded first arm and alternating order.
    first = random.Random(record["seed"]).randrange(2)
    for number, pair in enumerate(pairs, 1):
        expected_order = run.ARMS if (first + number - 1) % 2 == 0 else run.ARMS[::-1]
        if pair["order"] != list(expected_order):
            raise ValueError(f"pair {number}: invalid run order")
        for arm in run.ARMS:
            row = pair[arm]
            label = f"pair {number} {arm}"
            if row["pass"] is not True:
                raise ValueError(f"{label}: incomplete run ({row['status']})")
            if not (0 <= row["handoff_s"] <= row["elapsed_s"] <= record["timeout_s"]
                    and row["elapsed_s"] > 0 and math.isfinite(row["elapsed_s"])):
                raise ValueError(f"{label}: invalid elapsed time")
            if record["pi"]:
                expected = ["map", "show", "skill"] if arm == "ocai" else []
                if row["model"] != record["pi"] or row["workflow"] != expected:
                    raise ValueError(f"{label}: model or workflow mismatch")
                if legacy:
                    if "session_sha256" in row or "system_sha256" in record:
                        raise ValueError("unexpected context audit for legacy runner")
                    continue
                key = row["session_sha256"]
                if not re.fullmatch(r"[a-f0-9]{64}", key) or key in sessions:
                    raise ValueError(f"{label}: missing or reused session")
                sessions.add(key)
                if (not re.fullmatch(r"[a-f0-9]{64}", record["system_sha256"])
                        or row["system_sha256"] != record["system_sha256"]
                        or row["request_sha256"] != run.digest(run.request_for(prompt, arm).strip())):
                    raise ValueError(f"{label}: context mismatch")

    # Recompute from original times, not from replay duration or rounded ratios.
    stats = [{arm: pair[arm] for arm in run.ARMS} for pair in pairs]
    summary = run.summarize(stats)
    for number, (pair, computed) in enumerate(zip(pairs, stats), 1):
        if any(pair[k] != computed[k] for k in ("saved_s", "speedup")):
            raise ValueError(f"pair {number}: pair statistics mismatch")
    if summary != record["summary"]:
        raise ValueError("summary mismatch")

    seen = set()
    for pair in pairs:
        for arm in run.ARMS:
            row = pair[arm]
            name = row["id"]
            if not re.fullmatch(r"[0-9a-f]{12}\.ml", name) or name in seen:
                raise ValueError(f"invalid submission ID: {name}")
            seen.add(name)
            path = folder / name
            if path.is_symlink() or not path.is_file():
                raise ValueError(f"missing submission or symlink: {name}")
            if run.digest(path.read_bytes()) != row["source_sha256"]:
                raise ValueError(f"source hash mismatch: {name}")
    return summary


def replay(folder):
    record = json.loads((folder / "results.json").read_text())
    summary = validate(folder, record)
    pairs = record["pairs"]
    if record["pi"] and record["runner_sha256"] != LEGACY_RUNNER:
        print(f"Verified {len(pairs) * 2} distinct session fingerprints and matching prompts.")
    print("Rebuilding submissions. Times below are from the original agent runs.")
    for number, pair in enumerate(pairs, 1):
        for arm in run.ARMS:
            row = pair[arm]
            result = {"status": "built", "source_sha256": row["source_sha256"]}
            run.grade(result, folder / row["id"])
            if not result.get("pass") or result["status"] != row["status"]:
                raise ValueError(f"pair {number} {arm}: replay failed ({result['status']})")
            print(f"{number}  {arm:5}  {row['id']}  {row['elapsed_s']:.3f} s  {result['status']}")

    print(f"{summary['comparable_pairs']}/{len(pairs)} comparable pairs; "
          f"median speedup (plain / ocai): {summary['median_speedup']:.4f}x")
    saved = median(pair["saved_s"] for pair in pairs)
    delta = f"{abs(saved):.2f} s {'longer' if saved < 0 else 'shorter'}" if saved else "no change"
    print(f"Median paired difference with ocai: {delta}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", nargs="?", type=Path, default=run.HERE / "pilot",
                        help="trusted results directory (default: published pilot)")
    os.environ.update(DUNE_CACHE="disabled", DUNE_PROFILE="dev")
    try:
        replay(parser.parse_args().folder)
    except (OSError, ValueError, KeyError, TypeError) as exc:
        sys.exit(f"ocai: cannot replay benchmark: {exc}")
