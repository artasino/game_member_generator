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
# Maximum increases per scenario mean and individual seed, in pairs.
REPEAT_LIMITS = {
    "peakNonfixedTeammateCount": (0.5, 1),
    "peakOpponentCount": (1, 2),
    "consecutiveNonfixedTeammateRepeats": (1, 2),
    "consecutiveOpponentRepeats": (3, 6),
}
REPEAT_METRICS = set(REPEAT_LIMITS)
WAIT_METRICS = ("consecutiveWaitsIncludingChildcare", "longestWaitIncludingChildcare")
OPPORTUNITY_METRICS = (
    "consecutiveRestFloor", "consecutiveRestAboveFloor",
    "sameGenderPersonalAucPlayers", "sameGenderPersonalAucBottomDecile",
)
OVERLAP_METRICS = (
    "previousCourtComparisons", "previousCourtOverlapMeanSquare",
    *(f"previousCourtOverlapShare{i}" for i in range(4)),
)
PERSONAL_COVERAGE = {
    role + "SlotCoverage" + summary
    for role in ("teammate", "opponent")
    for summary in ("Mean", "BottomDecile")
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


# Coverage limits are absolute shares. The second limit protects a single
# seed from a larger regression hidden by gains in the other seeds.
COVERAGE_LIMITS = (0.03, 0.10)
SAME_COURT_GATES = {
    **dict.fromkeys(
        ("CoverageAuc", "FinalCoverage", "MinPlayerCoverage", "CompletePlayerShare",
         "CoverageAt5", "CoverageAt10", "CoverageAt15",
         "MinPlayerCoverageAt5", "MinPlayerCoverageAt10", "MinPlayerCoverageAt15"),
        (-1, *COVERAGE_LIMITS),
    ),
    "CountSpread": (1, 1, 3),
    "StdDev": (1, 0.25, 0.75),
    "FirstCompleteRound": (1, 1, 3),
}
CHECKPOINTS = (5, 10, 15)
SLOT_COVERAGE_SUMMARIES = ("Mean", "BottomDecile")
SAME_GENDERS = ("male", "female")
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
        for metric in ("Coverage", "MinPlayerCoverage"):
            checkpoints = {
                f"{gender}SameCourt{metric}At{n}"
                for n in CHECKPOINTS if n <= updated["rounds"]
                for gender in SAME_GENDERS
            }
            if checkpoints and checkpoints <= extra:
                extra -= checkpoints
        slot_coverage = {
            f"sameGenderSlotCoverage{summary}At{n}"
            for n in CHECKPOINTS if n <= updated["rounds"]
            for summary in SLOT_COVERAGE_SUMMARIES
        }
        if slot_coverage <= extra:
            extra -= slot_coverage
        if REPEAT_METRICS <= extra:
            extra -= REPEAT_METRICS
        if PERSONAL_COVERAGE <= extra:
            extra -= PERSONAL_COVERAGE
        if extra.issuperset(OVERLAP_METRICS):
            extra.difference_update(OVERLAP_METRICS)
        if extra.issuperset(OPPORTUNITY_METRICS):
            extra.difference_update(OPPORTUNITY_METRICS)
        if extra.issuperset(WAIT_METRICS):
            extra.difference_update(WAIT_METRICS)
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
        if group and (group[0][1].keys() != original.keys() or group[0][2].keys() != updated.keys()):
            raise ValueError(f"Inconsistent metrics for scenario {key[0]}")
        group.append((key[1], original, updated))

    return groups


def metric_mean(metric, rows):
    if metric == "sameGenderPersonalAucBottomDecile":
        rows = (row for row in rows if row.get("sameGenderPersonalAucPlayers", 0) > 0)
    if metric.startswith("previousCourtOverlap"):
        rows = (row for row in rows if row.get("previousCourtComparisons", 0) > 0)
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
        for metric in sorted(group[0][2].keys() - {"courts", "fingerprint"}):
            before_mean = metric_mean(metric, (original for _, original, _ in group))
            after_mean = metric_mean(metric, (updated for _, _, updated in group))
            delta = None if before_mean is None or after_mean is None else after_mean - before_mean
            print(scenario, metric, format_mean(before_mean), format_mean(after_mean),
                  "n/a" if delta is None else f"{delta:+.9g}", sep="\t")
        changes = {
            metric: sum(original[metric] != updated[metric] for _, original, updated in group)
            for metric in ("fingerprint", "courts")
        }
        print(f"{scenario}\tchanged fingerprints\t{changes['fingerprint']}/{len(group)}")
        print(f"{scenario}\tchanged court counts\t{changes['courts']}/{len(group)}")
        identical &= all(
            original[metric] == updated[metric]
            for _, original, updated in group
            for metric in original.keys() - {"ms"}
        )
    return identical


def metric_value(row, metric):
    value = row[metric]
    if metric.endswith("SameCourtFirstCompleteRound") and value == 0:
        # Rank an unfinished run one round after the session ends.
        value = row["rounds"] + 1
    return Fraction(str(value))


def check_change(regressions, scenario, metric, changes, mean_limit, seed_limit=None):
    average = mean(change for _, change in changes)
    seed, worst = max(changes, key=lambda entry: entry[1])
    if average > Fraction(str(mean_limit)):
        regressions.append(
            f"{scenario} {metric}: mean regressed by {float(average):.6g} (limit {mean_limit})"
        )
    elif seed_limit is not None and worst > Fraction(str(seed_limit)):
        regressions.append(
            f"{scenario} {metric}: seed {seed} regressed by {float(worst):.6g} (limit {seed_limit})"
        )


def check_same_court(regressions, scenario, group):
    for gender in SAME_GENDERS:
        prefix = gender + "SameCourt"
        eligible = []
        for seed, original, updated in group:
            key = prefix + "EligiblePairs"
            if key not in original:
                continue
            if original[key] != updated[key]:
                raise ValueError(f"{scenario} seed {seed}: differing {key}")
            if original[key] > 0:
                eligible.append((seed, original, updated))
        if not eligible:
            continue

        # Count lost completions directly so a gain on another seed cannot
        # cancel a seed that used to finish.
        complete = prefix + "Complete"
        lost = [
            seed for seed, original, updated in eligible
            if original[complete] > updated[complete]
        ]
        if lost:
            regressions.append(f"{scenario} {complete}: lost completion on seeds {lost} (limit 0)")

        for suffix, (direction, mean_limit, seed_limit) in SAME_COURT_GATES.items():
            metric = prefix + suffix
            if metric not in eligible[0][1]:
                continue
            changes = [
                (seed, direction * (metric_value(updated, metric) - metric_value(original, metric)))
                for seed, original, updated in eligible
            ]
            check_change(regressions, scenario, metric, changes, mean_limit, seed_limit)


def check_combined_courts(regressions, groups):
    """Keep completion counts by scenario, and compare means across scenarios."""
    for gender in SAME_GENDERS:
        prefix = gender + "SameCourt"
        averages = defaultdict(list)
        for scenario, group in groups.items():
            eligible = []
            for seed, original, updated in group:
                key = prefix + "EligiblePairs"
                if original[key] != updated[key]:
                    raise ValueError(f"{scenario} seed {seed}: differing {key}")
                if original[key]:
                    eligible.append((seed, original, updated))
            if not eligible:
                continue
            complete = prefix + "Complete"
            if sum(a[complete] - b[complete] for _, a, b in eligible) > 0:
                regressions.append(f"{scenario} {complete}: fewer completed runs")
            for suffix, (direction, _, limit) in SAME_COURT_GATES.items():
                if suffix in ("CountSpread", "CoverageAt5", "CoverageAt15",
                              "MinPlayerCoverageAt5", "MinPlayerCoverageAt15"):
                    continue
                metric = prefix + suffix
                if metric not in eligible[0][1]:
                    continue
                changes = [
                    (seed, direction * (metric_value(b, metric) - metric_value(a, metric)))
                    for seed, a, b in eligible
                ]
                averages[suffix].append((scenario, mean(x for _, x in changes)))
                # One missing pair can change the completion status of two
                # players. Protect actual minimum coverage on every seed.
                per_seed = None if suffix in ("CompletePlayerShare", "FirstCompleteRound") else limit
                scenario_limit = min(limit, 0.05) if direction < 0 else limit
                check_change(regressions, scenario, metric, changes, scenario_limit, per_seed)
        for suffix, changes in averages.items():
            check_change(regressions, "all scenarios", prefix + suffix, changes,
                         SAME_COURT_GATES[suffix][1])


def check_personal_quality(regressions, scenario, group):
    coverage = PERSONAL_COVERAGE | {
        f"sameGenderSlotCoverageBottomDecileAt{n}" for n in CHECKPOINTS
    }
    # Older benchmark baselines lack these observations.
    for metric in sorted((coverage | REPEAT_METRICS) & group[0][1].keys()):
        changes = []
        for seed, original, updated in group:
            for row in (original, updated):
                value = row[metric]
                if metric in coverage:
                    valid = type(value) in (int, float) and 0 <= value <= 1
                else:
                    valid = type(value) is int and value >= 0
                if not valid:
                    raise ValueError(f"{scenario} seed {seed}: invalid {metric}")
            delta = metric_value(updated, metric) - metric_value(original, metric)
            changes.append((seed, -delta if metric in coverage else delta))
        check_change(regressions, scenario, metric, changes,
                     *REPEAT_LIMITS.get(metric, COVERAGE_LIMITS))


def quality_regressions(before, after, *, combined=False):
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
    groups = matched_groups(before, after)
    limits = QUALITY_INCREASE_LIMITS.copy()
    if combined:
        check_combined_courts(regressions, groups)
        limits.pop("genderAppearanceGap")
        limits["constrainedAppearanceDeviation"] = 0
    for scenario, group in groups.items():
        if combined:
            check_personal_quality(regressions, scenario, group)
        for metric, limit in limits.items():
            # Exact decimal arithmetic keeps changes at a threshold from failing
            # due to floating-point subtraction or averaging.
            changes = [
                (seed, metric_value(updated, metric) - metric_value(original, metric))
                for seed, original, updated in group
            ]
            previous_count = len(regressions)
            check_change(regressions, scenario, metric, changes, limit)
            if metric == "maxRestStreak" and len(regressions) == previous_count:
                worst_before = max(original[metric] for _, original, _ in group)
                worst_after = max(updated[metric] for _, _, updated in group)
                if worst_after > worst_before:
                    regressions.append(
                        f"{scenario} {metric}: worst seed increased from {worst_before} "
                        f"to {worst_after} (limit 0)"
                    )

        if not combined:
            check_same_court(regressions, scenario, group)

        for metric in DIVERSITY_METRICS:
            total_before = sum(original[metric] for _, original, _ in group)
            total_after = sum(updated[metric] for _, _, updated in group)
            if total_after * 10 < total_before * 9:
                drop = 1 - total_after / total_before
                regressions.append(f"{scenario} {metric}: fell by {drop:.2%} (limit 10%)")

        # Compare per-seed rates. Count opportunities lost from a matched
        # baseline seed as failures, including when none remain.
        rate_changes = [
            Fraction(updated[SUCCESSES], max(original[OPPORTUNITIES], updated[OPPORTUNITIES]))
            - Fraction(original[SUCCESSES], original[OPPORTUNITIES])
            for _, original, updated in group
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
    parser.add_argument("--combined", action="store_true",
                        help="Check same-gender averages across scenarios with local safeguards.")
    args = parser.parse_args()
    if args.combined and not args.check_quality:
        parser.error("--combined requires --check-quality")

    try:
        before, after = read_runs(args.before), read_runs(args.after)
        regressions = quality_regressions(before, after, combined=args.combined) if args.check_quality else []
        if args.combined:
            for change in quality_regressions(before, after):
                print(f"Individual comparison: {change}")
        identical = compare(before, after)
    except (OSError, ValueError, KeyError) as error:
        parser.error(str(error))
    if regressions:
        parser.exit(1, "Match quality regressed:\n" + "\n".join(regressions) + "\n")
    if args.require_identical and not identical:
        parser.exit(1, "Non-timing values changed.\n")


if __name__ == "__main__":
    main()
