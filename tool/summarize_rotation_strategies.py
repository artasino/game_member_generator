"""Summarize matched strategy runs from one or two match-quality logs."""

import argparse
from collections import Counter, defaultdict
import json
import math
from pathlib import Path
from statistics import mean
import re

from compare_match_quality import (
    OPPORTUNITY_METRICS, OVERLAP_METRICS, WAIT_METRICS, TEST_FAILURE, format_mean, metric_mean,
)


OPTIONAL_METRICS = (
    *OVERLAP_METRICS, *OPPORTUNITY_METRICS, *WAIT_METRICS,
    "teammateSlotCoverageBottomDecile", "opponentSlotCoverageBottomDecile",
)
LEGACY_STRATEGIES = ("normal", "always", "everyThird")
STRATEGIES = (*LEGACY_STRATEGIES, "decline")
# Allow variation of two out of 66 female pairs globally and one of a
# player's 11 possible partners in the 13m/12f gender-separated scenario.
ODD_COVERAGE_TOLERANCES = {
    "femaleSameCourtCoverageAuc": 2 / 66,
    "femaleSameCourtFinalCoverage": 2 / 66,
    "femaleSameCourtMinPlayerCoverage": 1 / 11,
}
TEST_START = re.compile(r"^\d+:\d+\s+\+\d+: (\w+) seed=(\d+) strategy=(\w+)$")
OFFER_METRICS = (
    "offeredNormalNewSameCourtPairs", "offeredAlternativeNewSameCourtPairs",
    "offeredNewSameCourtPairsDelta", "offeredNormalNewTeammatePairs",
    "offeredAlternativeNewTeammatePairs", "offeredNewTeammatePairsDelta",
    "offeredAdditionalRestEvents",
)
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
        if any(metric in row for metric in OFFER_METRICS):
            for metric in OFFER_METRICS:
                value = row.get(metric)
                if type(value) is not int or (value < 0 and not metric.endswith("Delta")):
                    raise ValueError(f"{location}: invalid {metric}")
            for pair_type in ("SameCourt", "Teammate"):
                normal = row[f"offeredNormalNew{pair_type}Pairs"]
                alternative = row[f"offeredAlternativeNew{pair_type}Pairs"]
                if row[f"offeredNew{pair_type}PairsDelta"] != alternative - normal:
                    raise ValueError(f"{location}: inconsistent offered {pair_type} pairs")
            if not row["offers"] and any(row[metric] for metric in OFFER_METRICS):
                raise ValueError(f"{location}: offer metrics without offers")
        runs[key] = row

    if not runs:
        raise ValueError(f"{path}: no benchmark records")
    if announced - runs.keys():
        raise ValueError(f"{path}: missing runs for {sorted(announced - runs.keys())}")
    if announced and not completed:
        raise ValueError(f"{path}: benchmark did not finish")
    return runs


def matched_groups(after, before=None):
    has_decline = any(key[-1] == "decline" for key in after)
    strategies = STRATEGIES if has_decline else LEGACY_STRATEGIES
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
        for expected in strategies:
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


def repeated_additional_rests(row):
    # Count second and later requests within one session, never across seeds.
    return sum(count - 1 for count in row["additionalRestsByPlayer"].values() if count)


def summarize(after, before=None):
    groups = matched_groups(after, before)
    reference_label = "before mean" if before is not None else "normal mean"
    print("scenario", "strategy", "seeds", "metric", reference_label, "mean", "delta", sep="\t")
    for (scenario, strategy), pairs in groups.items():
        for metric in (*METRICS, *OPTIONAL_METRICS):
            present = [metric in row for pair in pairs for row in pair]
            if not any(present):
                continue
            if not all(present) and metric not in OPTIONAL_METRICS:
                raise ValueError(f"{scenario} {strategy}: missing {metric} in matched runs")
            original = metric_mean(metric, (reference for reference, _ in pairs))
            current = metric_mean(metric, (row for _, row in pairs))
            delta = "n/a" if original is None or current is None else f"{current - original:+.6g}"
            print(scenario, strategy, len(pairs), metric, format_mean(original),
                  format_mean(current), delta, sep="\t")
        for metric in OFFER_METRICS:
            references, current_rows = zip(*pairs)
            totals = []
            for rows in (references, current_rows):
                present = [metric in row for row in rows]
                if any(present) and not all(present):
                    raise ValueError(f"{scenario} {strategy}: missing {metric} in matched runs")
                totals.append(sum(row[metric] for row in rows) if all(present) else None)
            original, current = totals
            if original is None and current is None:
                continue
            delta = "n/a" if original is None or current is None else f"{current - original:+d}"
            print(scenario, strategy, len(pairs), f"{metric} (sum)",
                  format_mean(original), format_mean(current), delta, sep="\t")
        original = mean(repeated_additional_rests(a) for a, _ in pairs)
        current = mean(repeated_additional_rests(b) for _, b in pairs)
        print(scenario, strategy, len(pairs), "repeatedAdditionalRestEvents",
              format_mean(original), format_mean(current), f"{current - original:+.6g}", sep="\t")
        rests = Counter()
        for _, row in pairs:
            rests.update(row["additionalRestsByPlayer"])
        print(scenario, strategy, len(pairs), "additional rests by player (sum)",
              "", json.dumps(rests, sort_keys=True), "", sep="\t")


def check_quality(runs):
    groups = matched_groups(runs)
    if ("odd", "normal") not in groups:
        raise ValueError("Quality check requires the odd scenario")
    failures = []
    for strategy in STRATEGIES:
        for normal, row in groups.get(("odd", strategy), ()):
            label = f"odd seed={row['seed']} strategy={strategy}"
            offers = row["offers"]
            accepted = row["acceptedOffers"]
            expected = {"always": offers, "everyThird": offers // 3}.get(strategy, 0)
            if strategy in ("always", "everyThird") and not accepted:
                failures.append(f"{label}: no accepted offers ({offers} offered)")
            elif accepted != expected:
                failures.append(f"{label}: accepted {accepted} of {offers} offers, expected {expected}")

            if strategy == "decline" and not 0 < offers <= normal["offers"]:
                failures.append(f"{label}: expected between 1 and {normal['offers']} offers, got {offers}")

            rests = row["additionalRestEvents"]
            streak = row["maxAdditionalRestStreak"]
            if not accepted:
                if rests or streak:
                    failures.append(f"{label}: additional rests without any acceptance")
            elif not accepted <= rests <= 2 * accepted or not 2 <= streak <= 3:
                failures.append(f"{label}: invalid or excessive additional rests ({rests} events, streak {streak})")
            # Discourage repeatedly burdening the same person while allowing a
            # short run to begin with a few events for the same player.
            highest = max(row["additionalRestsByPlayer"].values(), default=0)
            if highest > max(3, accepted / 2):
                failures.append(f"{label}: one player took {highest} additional rests in {accepted} acceptances")

            if strategy == "normal":
                continue
            for metric, tolerance in ODD_COVERAGE_TOLERANCES.items():
                if metric not in normal or metric not in row:
                    failures.append(f"{label}: missing {metric}")
                elif normal[metric] - row[metric] > tolerance + 1e-9:
                    failures.append(
                        f"{label}: {metric} fell from {normal[metric]:.4f} to {row[metric]:.4f}"
                        f" (allowed drop {tolerance:.4f})"
                    )
    if failures:
        raise ValueError("Strategy quality check failed:\n" + "\n".join(failures))

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path, help="Expanded reporter or JSONL log")
    parser.add_argument("--before", type=Path, help="Compare the same strategy against an earlier log")
    parser.add_argument("--check-quality", action="store_true",
                        help="Check offers, rest burden and female coverage in the odd scenario")
    args = parser.parse_args()
    try:
        runs = read_runs(args.log)
        before = read_runs(args.before) if args.before else None
        if args.check_quality:
            check_quality(runs)
        summarize(runs, before)
    except (OSError, ValueError, KeyError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
