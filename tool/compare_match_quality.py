"""Compare scenario means from two match-quality benchmark logs."""

import argparse
from collections import defaultdict
from fractions import Fraction
import json
import math
from pathlib import Path
import re
from statistics import mean


TEST_START = re.compile(r"^\d+:\d+\s+\+\d+: (\w+) seed=(\d+)$")
TEST_FAILURE = re.compile(r"^\d+:\d+\s+\+\d+\s+-[1-9]\d*:")
REQUIRED = {"rounds", "courts", "fingerprint", "ms"}
QUALITY_INCREASE_LIMITS = {
    "maxRestStreak": 0,
    "consecutiveRestEvents": 0,
    "genderAppearanceGap": 0.25,
    "constrainedAppearanceDeviation": 0.25,
    "sessionMixedMeanAbsoluteDeviation": 0.25,
    "mixedMeanAbsoluteDeviation": 0.25,
    "nonfixedMixedMeanAbsoluteDeviation": 0.25,
    "repeatedQuartets": 3,
}
DIVERSITY_METRICS = ("uniqueTeammatePairs", "uniqueOpponentPairs")
SUCCESSES = "mixedFixedPairSuccesses"
OPPORTUNITIES = "mixedFixedPairOpportunities"
QUALITY_METRICS = {*QUALITY_INCREASE_LIMITS, *DIVERSITY_METRICS, SUCCESSES, OPPORTUNITIES}
QUALITY_COUNTS = {
    "maxRestStreak", "consecutiveRestEvents", "repeatedQuartets",
    *DIVERSITY_METRICS, SUCCESSES, OPPORTUNITIES,
}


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
        if not line or (path.suffix != ".jsonl" and not line.startswith("{")):
            continue

        record = json.loads(line)
        if not isinstance(record, dict):
            raise ValueError(f"{path}:{number}: expected a benchmark object")
        scenario, seed = record.pop("scenario"), record.pop("seed")
        if not isinstance(scenario, str) or not scenario or type(seed) is not int:
            raise ValueError(f"{path}:{number}: invalid scenario or seed")
        key = (scenario, seed)
        if key in runs:
            raise ValueError(f"{path}:{number}: duplicate run for {key}")
        if not REQUIRED <= record.keys():
            raise ValueError(f"{path}:{number}: missing required metrics")
        courts = record["courts"]
        if not isinstance(courts, dict) or any(type(count) is not int or count < 0 for count in courts.values()):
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


SAME_COURT_GROUPS = ("male", "female", "cross", "all")
SAME_COURT_METRICS = {
    gender + "SameCourt" + suffix
    for gender in SAME_COURT_GROUPS
    for suffix in ("EligiblePairs", "CoverageAuc", "FinalCoverage", "Complete",
                   "FirstCompleteRound", "CountSpread", "Mean", "StdDev")
}

PLAYER_COVERAGE_METRICS = {
    group + "SameCourt" + suffix
    for group in SAME_COURT_GROUPS
    for suffix in ("MinPlayerCoverage", "CompletePlayerShare")
}


def matched_groups(before, after):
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
        # Accept complete metric extensions for the v3.28 and v3.31 baselines.
        extra = updated.keys() - original.keys()
        checkpoints = {
            f"{gender}SameCourtCoverageAt{n}"
            for n in (5, 10, 15) if n <= updated["rounds"]
            for gender in ("male", "female")
        }
        if checkpoints and checkpoints <= extra:
            extra -= checkpoints
        accepted_extensions = (
            set(),
            SAME_COURT_METRICS,
            PLAYER_COVERAGE_METRICS,
            SAME_COURT_METRICS | PLAYER_COVERAGE_METRICS,
        )
        incomplete_same_court = (
            bool(extra & PLAYER_COVERAGE_METRICS)
            and not SAME_COURT_METRICS <= updated.keys()
        )
        if (
            original.keys() - updated.keys()
            or extra not in accepted_extensions
            or incomplete_same_court
        ):
            raise ValueError(f"Differing metrics for {key}")
        group = groups[key[0]]
        if group and (group[0][0].keys() != original.keys() or group[0][1].keys() != updated.keys()):
            raise ValueError(f"Inconsistent metrics for scenario {key[0]}")
        group.append((original, updated))

    return groups


def metric_mean(metric, rows):
    group, separator, suffix = metric.partition("SameCourt")
    if separator and suffix != "EligiblePairs":
        rows = (row for row in rows if row.get(group + "SameCourtEligiblePairs", 1) > 0)
    values = [row[metric] for row in rows if metric in row]
    # Zero denotes incomplete coverage, not an instant completion.
    if metric.endswith("SameCourtFirstCompleteRound"):
        values = [v for v in values if v > 0]
    return mean(values) if values else None


def format_mean(value):
    return "n/a" if value is None else f"{value:.9g}"


def compare(before, after):
    groups = matched_groups(before, after)
    identical = True
    print("scenario\tmetric\tbefore mean\tafter mean\tdelta")
    for scenario, group in groups.items():
        for metric in sorted(group[0][1].keys() - {"courts", "fingerprint"}):
            before_mean = metric_mean(metric, (original for original, _ in group))
            after_mean = metric_mean(metric, (updated for _, updated in group))
            delta = None if before_mean is None or after_mean is None else after_mean - before_mean
            print(scenario, metric, format_mean(before_mean), format_mean(after_mean),
                  "n/a" if delta is None else f"{delta:+.9g}", sep="\t")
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


def quality_regressions(before, after):
    for side, runs in (("before", before), ("after", after)):
        for key, row in runs.items():
            missing = QUALITY_METRICS - row.keys()
            if missing:
                raise ValueError(f"{side} {key}: missing quality metrics {sorted(missing)}")
            for metric in QUALITY_METRICS:
                value = row[metric]
                if (
                    type(value) not in (int, float)
                    or not math.isfinite(value)
                    or value < 0
                    or (metric in QUALITY_COUNTS and type(value) is not int)
                ):
                    raise ValueError(f"{side} {key}: invalid quality metric {metric}")
            if row[SUCCESSES] > row[OPPORTUNITIES]:
                raise ValueError(f"{side} {key}: fixed-pair successes exceed opportunities")

    regressions = []
    for scenario, group in matched_groups(before, after).items():
        for metric, limit in QUALITY_INCREASE_LIMITS.items():
            # Exact decimal arithmetic keeps changes at a threshold from failing
            # due to floating-point subtraction or averaging.
            increase = mean(
                Fraction(str(updated[metric])) - Fraction(str(original[metric]))
                for original, updated in group
            )
            if increase > Fraction(str(limit)):
                regressions.append(f"{scenario} {metric}: increased by {float(increase):.6g} (limit {limit})")

        for metric in DIVERSITY_METRICS:
            total_before = sum(original[metric] for original, _ in group)
            total_after = sum(updated[metric] for _, updated in group)
            if total_after * 10 < total_before * 9:
                drop = 1 - total_after / total_before
                regressions.append(f"{scenario} {metric}: fell by {drop:.2%} (limit 10%)")

        # Compare per-seed rates. Count opportunities lost from a matched
        # baseline seed as failures, including when none remain.
        rate_changes = [
            Fraction(updated[SUCCESSES], max(original[OPPORTUNITIES], updated[OPPORTUNITIES]))
            - Fraction(original[SUCCESSES], original[OPPORTUNITIES])
            for original, updated in group
            if original[OPPORTUNITIES]
        ]
        if rate_changes:
            drop = -mean(rate_changes)
            if drop > Fraction(5, 100):
                regressions.append(
                    f"{scenario} mixed fixed-pair success rate: fell by "
                    f"{float(drop) * 100:.2f} percentage points (limit 5)"
                )
    return regressions


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    parser.add_argument("--require-identical", action="store_true", help="Fail if any non-timing value changes.")
    parser.add_argument("--check-quality", action="store_true", help="Fail if scenario quality regresses beyond its limits.")
    args = parser.parse_args()

    try:
        before, after = read_runs(args.before), read_runs(args.after)
        regressions = quality_regressions(before, after) if args.check_quality else []
        identical = compare(before, after)
    except (OSError, ValueError, KeyError) as error:
        parser.error(str(error))
    if regressions:
        parser.exit(1, "Match quality regressed:\n" + "\n".join(regressions) + "\n")
    if args.require_identical and not identical:
        parser.exit(1, "Non-timing values changed.\n")


if __name__ == "__main__":
    main()
