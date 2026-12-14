"""Compare scenario means from two match-quality benchmark logs."""

import argparse
from collections import defaultdict
import json
import math
from pathlib import Path
import re
from statistics import mean


TEST_START = re.compile(r"^\d+:\d+\s+\+\d+: (\w+) seed=(\d+)$")
TEST_FAILURE = re.compile(r"^\d+:\d+\s+\+\d+\s+-[1-9]\d*:")
REQUIRED = {"rounds", "courts", "fingerprint", "ms"}


def read_runs(path):
    runs = {}
    announced = set()
    completed = False
    for number, raw in enumerate(path.read_text().splitlines(), start=1):
        line = raw.strip()
        if TEST_FAILURE.match(line) or "Some tests failed." in line or line.endswith("[E]"):
            raise ValueError(f"{path}:{number}: benchmark failed")
        if "All tests passed!" in line:
            completed = True
        start = TEST_START.fullmatch(line)
        if start:
            announced.add((start[1], int(start[2])))
        if not line.startswith("{"):
            continue

        record = json.loads(line)
        scenario, seed = record.pop("scenario"), record.pop("seed")
        if not isinstance(scenario, str) or not scenario or type(seed) is not int:
            raise ValueError(f"{path}:{number}: invalid scenario or seed")
        key = (scenario, seed)
        if key in runs:
            raise ValueError(f"{path}:{number}: duplicate run for {key}")
        if not REQUIRED <= record.keys():
            raise ValueError(f"{path}:{number}: missing required metrics")
        courts = record["courts"]
        if not isinstance(courts, dict) or any(type(count) is not int for count in courts.values()):
            raise ValueError(f"{path}:{number}: invalid court counts")
        for metric, value in record.items():
            if metric == "courts":
                continue
            if type(value) not in (int, float) or not math.isfinite(value):
                raise ValueError(f"{path}:{number}: invalid metric {metric}")
        if type(record["rounds"]) is not int or record["rounds"] < 1:
            raise ValueError(f"{path}:{number}: invalid round count")
        runs[key] = record

    if not runs:
        raise ValueError(f"{path}: no benchmark records")
    if announced - runs.keys():
        raise ValueError(f"{path}: missing runs for {sorted(announced - runs.keys())}")
    if announced and not completed:
        raise ValueError(f"{path}: benchmark did not finish")
    return runs


def compare(before, after):
    if before.keys() != after.keys():
        raise ValueError(
            f"Unmatched runs. Missing from before: {sorted(after.keys() - before.keys())}. "
            f"Missing from after: {sorted(before.keys() - after.keys())}."
        )

    groups = defaultdict(list)
    for key, original in sorted(before.items()):
        updated = after[key]
        if original["rounds"] != updated["rounds"]:
            raise ValueError(f"Differing round counts for {key}")
        if original.keys() != updated.keys():
            raise ValueError(f"Differing metrics for {key}")
        group = groups[key[0]]
        if group and group[0][0].keys() != original.keys():
            raise ValueError(f"Inconsistent metrics for scenario {key[0]}")
        group.append((original, updated))

    identical = True
    print("scenario\tmetric\tbefore mean\tafter mean\tdelta")
    for scenario, group in groups.items():
        for metric in sorted(group[0][0].keys() - {"courts", "fingerprint"}):
            before_mean = mean(original[metric] for original, _ in group)
            after_mean = mean(updated[metric] for _, updated in group)
            print(f"{scenario}\t{metric}\t{before_mean:.9g}\t{after_mean:.9g}\t{after_mean - before_mean:+.9g}")
        changes = {
            metric: sum(original[metric] != updated[metric] for original, updated in group)
            for metric in ("fingerprint", "courts")
        }
        print(f"{scenario}\tchanged fingerprints\t{changes['fingerprint']}/{len(group)}")
        print(f"{scenario}\tchanged court counts\t{changes['courts']}/{len(group)}")
        identical &= all(
            original[metric] == updated[metric]
            for original, updated in group
            for metric in original.keys() - {"ms"}
        )
    return identical


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    parser.add_argument("--require-identical", action="store_true", help="Fail if any non-timing value changes.")
    args = parser.parse_args()

    try:
        identical = compare(read_runs(args.before), read_runs(args.after))
    except (OSError, ValueError, KeyError) as error:
        parser.error(str(error))
    if args.require_identical and not identical:
        parser.exit(1, "Non-timing values changed.\n")


if __name__ == "__main__":
    main()
