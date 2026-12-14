"""Summarize matched strategy runs from one or two match-quality logs."""

import argparse
from collections import Counter, defaultdict
import json
import math
from pathlib import Path
import re

from compare_match_quality import TEST_FAILURE, format_mean, metric_mean


STRATEGIES = ("normal", "always", "everyThird")
TEST_START = re.compile(r"^\d+:\d+\s+\+\d+: (\w+) seed=(\d+) strategy=(\w+)$")
METRICS = (
    "offers", "acceptedOffers", "additionalRestEvents", "maxAdditionalRestStreak",
    "consecutiveRestEvents", "maxRestStreak", "appearanceMeanAbsoluteDeviation",
    "genderAppearanceGap", "constrainedAppearanceDeviation",
    "sessionMixedMeanAbsoluteDeviation", "uniqueTeammatePairs",
    "uniqueOpponentPairs", "repeatedQuartets", "sameGenderRosterRepeats",
    "maleTwoRoundRepeats", "femaleTwoRoundRepeats", "ms",
    *(
        f"{group}SameCourt{suffix}"
        for group in ("male", "female", "cross", "all")
        for suffix in ("CoverageAuc", "FinalCoverage", "MinPlayerCoverage",
                       "CompletePlayerShare", "Complete", "FirstCompleteRound", "CountSpread", "StdDev",
                       "CoverageAt5", "CoverageAt10", "CoverageAt15")
    ),
)


def read_runs(path):
    runs = {}
    announced = set()
    completed = False
    for number, raw in enumerate(path.read_text().splitlines(), 1):
        line = raw.strip()
        location = f"{path}:{number}"
        if TEST_FAILURE.match(line) or "Some tests failed." in line or line.endswith("[E]"):
            raise ValueError(f"{location}: benchmark failed")
        if "All tests passed!" in line:
            completed = True
        start = TEST_START.fullmatch(line)
        if start:
            announced.add((start[1], int(start[2]), start[3]))
        if not line.startswith("{"):
            continue

        row = json.loads(line)
        scenario, seed, strategy = (row[key] for key in ("scenario", "seed", "strategy"))
        if not isinstance(scenario, str) or not scenario or type(seed) is not int or strategy not in STRATEGIES:
            raise ValueError(f"{location}: invalid scenario, seed or strategy")
        key = (scenario, seed, strategy)
        if key in runs:
            raise ValueError(f"{location}: duplicate run {key}")

        for name in ("rounds", "offers", "acceptedOffers",
                     "additionalRestEvents", "maxAdditionalRestStreak"):
            value = row[name]
            if type(value) is not int or value < 0:
                raise ValueError(f"{location}: invalid {name}")
        if not 0 <= row["acceptedOffers"] <= row["offers"] <= row["rounds"] or row["rounds"] == 0:
            raise ValueError(f"{location}: invalid round or offer counts")
        rests = row["additionalRestsByPlayer"]
        if (not isinstance(rests, dict)
                or any(type(count) is not int or count <= 0 for count in rests.values())
                or sum(rests.values()) != row["additionalRestEvents"]):
            raise ValueError(f"{location}: invalid additional rest counts")
        for metric in METRICS:
            if metric in row and (type(row[metric]) not in (int, float) or not math.isfinite(row[metric])):
                raise ValueError(f"{location}: invalid {metric}")
        runs[key] = row

    if not runs:
        raise ValueError(f"{path}: no benchmark records")
    if announced - runs.keys():
        raise ValueError(f"{path}: missing runs for {sorted(announced - runs.keys())}")
    if announced and not completed:
        raise ValueError(f"{path}: benchmark did not finish")
    return runs


def matched_groups(after, before=None):
    if before is not None and before.keys() != after.keys():
        raise ValueError(
            f"Unmatched runs. Missing from before: {sorted(after.keys() - before.keys())}. "
            f"Missing from after: {sorted(before.keys() - after.keys())}."
        )

    groups = defaultdict(list)
    for scenario, seed, strategy in sorted(after):
        key = (scenario, seed, strategy)
        reference_key = (scenario, seed, "normal")
        if reference_key not in after:
            raise ValueError(f"Missing normal run for {(scenario, seed)}")
        for expected in STRATEGIES:
            if (scenario, seed, expected) not in after:
                raise ValueError(f"Missing {expected} run for {(scenario, seed)}")
        reference = before[key] if before is not None else after[reference_key]
        current = after[key]
        if reference["rounds"] != current["rounds"]:
            raise ValueError(f"Differing round counts for {key}")
        if reference["rounds"] != after[reference_key]["rounds"]:
            raise ValueError(f"Differing round counts across strategies for {key}")
        groups[scenario, strategy].append((reference, current))
    return groups


def summarize(after, before=None):
    groups = matched_groups(after, before)
    reference_label = "before mean" if before is not None else "normal mean"
    print("scenario", "strategy", "seeds", "metric", reference_label, "mean", "delta", sep="\t")
    for (scenario, strategy), pairs in groups.items():
        for metric in METRICS:
            present = [metric in row for pair in pairs for row in pair]
            if not any(present):
                continue
            if not all(present):
                raise ValueError(f"{scenario} {strategy}: missing {metric} in matched runs")
            original = metric_mean(metric, (reference for reference, _ in pairs))
            current = metric_mean(metric, (row for _, row in pairs))
            delta = "n/a" if original is None or current is None else f"{current - original:+.6g}"
            print(scenario, strategy, len(pairs), metric, format_mean(original),
                  format_mean(current), delta, sep="\t")
        rests = Counter()
        for _, row in pairs:
            rests.update(row["additionalRestsByPlayer"])
        print(scenario, strategy, len(pairs), "additional rests by player (sum)",
              "", json.dumps(rests, sort_keys=True), "", sep="\t")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path, help="Expanded reporter or JSONL log")
    parser.add_argument("--before", type=Path, help="Compare the same strategy against an earlier log")
    args = parser.parse_args()
    try:
        summarize(read_runs(args.log), read_runs(args.before) if args.before else None)
    except (OSError, ValueError, KeyError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
