"""Regression checks for the match-quality comparator."""

from contextlib import redirect_stdout
from copy import deepcopy
from io import StringIO
import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest

from compare_match_quality import (
    CHECKPOINTS, PLAYER_COVERAGE_METRICS, REPEAT_METRICS, SAME_COURT_METRICS, compare, metric_mean,
    quality_regressions, read_runs,
)


BASELINE = Path(__file__).resolve().parents[1] / "test/benchmark/baseline.jsonl"


class QualityComparisonTest(unittest.TestCase):
    def setUp(self):
        self.before = read_runs(BASELINE)
        self.after = deepcopy(self.before)

    def test_repeat_metrics_extension_requires_all_four_metrics(self):
        for row in self.after.values():
            row.update(dict.fromkeys(REPEAT_METRICS, 0))
        with redirect_stdout(StringIO()) as report:
            self.assertTrue(compare(self.before, self.after))
        self.assertIn("odd\tpeakOpponentCount\tn/a\t0\tn/a", report.getvalue())
        del next(iter(self.after.values()))["peakOpponentCount"]
        with self.assertRaisesRegex(ValueError, "Differing metrics"):
            compare(self.before, self.after)

    def test_previous_court_overlap_is_diagnostic_and_skips_first_appearances(self):
        for row in self.after.values():
            row.update(previousCourtComparisons=4, previousCourtOverlapMeanSquare=9,
                       previousCourtOverlapShare0=0, previousCourtOverlapShare1=0,
                       previousCourtOverlapShare2=0, previousCourtOverlapShare3=1)
        self.assertEqual(quality_regressions(self.before, self.after, combined=True), [])
        empty = {"previousCourtComparisons": 0, "previousCourtOverlapMeanSquare": 0}
        self.assertEqual(metric_mean("previousCourtOverlapMeanSquare",
                                     [empty, self.after["odd", 11]]), 9)
        self.assertIsNone(metric_mean("previousCourtOverlapMeanSquare", [empty]))

    def test_opportunity_metrics_are_optional_for_old_logs(self):
        for row in self.after.values():
            row.update(consecutiveRestFloor=0,
                       consecutiveWaitsIncludingChildcare=row["consecutiveRestEvents"],
                       longestWaitIncludingChildcare=row["maxRestStreak"],
                       consecutiveRestAboveFloor=row["consecutiveRestEvents"],
                       sameGenderPersonalAucPlayers=8,
                       sameGenderPersonalAucBottomDecile=0.5)
        self.assertEqual(quality_regressions(self.before, self.after, combined=True), [])
        metric = "sameGenderPersonalAucBottomDecile"
        empty = {"sameGenderPersonalAucPlayers": 0, metric: 0}
        self.assertEqual(metric_mean(metric, [empty, self.after["odd", 11]]), 0.5)
        self.assertIsNone(metric_mean(metric, [empty]))

    def remove_same_court_metrics(self):
        for runs in (self.before, self.after):
            for row in runs.values():
                for metric in list(row):
                    if "SameCourt" in metric:
                        del row[metric]

    def test_complete_same_court_extension_against_legacy_baseline(self):
        self.remove_same_court_metrics()
        for row in self.after.values():
            row.update(dict.fromkeys(SAME_COURT_METRICS, 0))
        self.assertEqual(quality_regressions(self.before, self.after), [])
        del next(iter(self.after.values()))["allSameCourtStdDev"]
        with self.assertRaisesRegex(ValueError, "Differing metrics"):
            quality_regressions(self.before, self.after)

    def test_player_coverage_extension_against_both_baselines(self):
        self.remove_same_court_metrics()
        for row in self.after.values():
            row.update(dict.fromkeys(SAME_COURT_METRICS | PLAYER_COVERAGE_METRICS, 0))
        self.assertEqual(quality_regressions(self.before, self.after), [])
        for row in self.before.values():
            row.update(dict.fromkeys(SAME_COURT_METRICS, 0))
        self.assertEqual(quality_regressions(self.before, self.after), [])
        del next(iter(self.after.values()))["allSameCourtMinPlayerCoverage"]
        with self.assertRaisesRegex(ValueError, "Differing metrics"):
            quality_regressions(self.before, self.after)

    def test_same_gender_slot_coverage_compares_with_and_without_baseline_values(self):
        for row in self.after.values():
            for checkpoint in CHECKPOINTS:
                row[f"sameGenderSlotCoverageMeanAt{checkpoint}"] = 0.75
                row[f"sameGenderSlotCoverageBottomDecileAt{checkpoint}"] = 0.5
        report = StringIO()
        with redirect_stdout(report):
            self.assertTrue(compare(self.before, self.after))
        self.assertIn("odd\tsameGenderSlotCoverageMeanAt5\tn/a\t0.75\tn/a", report.getvalue())

        self.before = deepcopy(self.after)
        for row in self.after.values():
            row["sameGenderSlotCoverageBottomDecileAt15"] = 0.25
        report = StringIO()
        with redirect_stdout(report):
            self.assertFalse(compare(self.before, self.after))
        self.assertIn(
            "odd\tsameGenderSlotCoverageBottomDecileAt15\t0.5\t0.25\t-0.25",
            report.getvalue(),
        )
        self.assertEqual(quality_regressions(self.before, self.after), [])

        del next(iter(self.after.values()))["sameGenderSlotCoverageMeanAt5"]
        with self.assertRaisesRegex(ValueError, "Differing metrics"):
            quality_regressions(self.before, self.after)

    def test_completion_round_means_exclude_incomplete_seeds(self):
        rows = [
            {"maleSameCourtFirstCompleteRound": 0, "maleSameCourtComplete": 0},
            {"maleSameCourtFirstCompleteRound": 4, "maleSameCourtComplete": 1},
            {"maleSameCourtFirstCompleteRound": 6, "maleSameCourtComplete": 1},
        ]
        self.assertEqual(metric_mean("maleSameCourtFirstCompleteRound", rows), 5)
        self.assertEqual(metric_mean("maleSameCourtComplete", rows), 2 / 3)
        self.assertIsNone(metric_mean("maleSameCourtFirstCompleteRound", rows[:1]))

    def test_baseline_and_timing_changes_pass(self):
        self.assertEqual(len(self.before), 24)
        for row in self.after.values():
            row["ms"] *= 100
        self.assertEqual(quality_regressions(self.before, self.after), [])

    def test_rest_increase_fails_even_with_other_scenario_improvement(self):
        self.after["odd", 11]["maxRestStreak"] += 1
        self.after["odd", 11]["consecutiveRestEvents"] += 1
        self.after["crowded", 11]["maxRestStreak"] -= 1
        self.after["crowded", 11]["consecutiveRestEvents"] -= 1
        failures = quality_regressions(self.before, self.after)
        self.assertEqual(len(failures), 2)
        self.assertTrue(all(failure.startswith("odd ") for failure in failures))

    def test_worst_rest_streak_fails_when_improvement_offsets_mean(self):
        for runs in (self.before, self.after):
            for seed in (11, 23, 37):
                runs["odd", seed]["maxRestStreak"] = 2
        self.after["odd", 11]["maxRestStreak"] = 3
        self.after["odd", 23]["maxRestStreak"] = 1
        failure, = quality_regressions(self.before, self.after)
        self.assertIn("maxRestStreak: worst seed", failure)

    def set_same_court_quality(self):
        self.remove_same_court_metrics()
        for runs in (self.before, self.after):
            for row in runs.values():
                row.update(dict.fromkeys(SAME_COURT_METRICS | PLAYER_COVERAGE_METRICS, 0))
                for gender in ("male", "female"):
                    prefix = gender + "SameCourt"
                    row[prefix + "EligiblePairs"] = 10
                    for suffix in ("CoverageAuc", "FinalCoverage", "MinPlayerCoverage",
                                   "CompletePlayerShare"):
                        row[prefix + suffix] = 0.5
                    for checkpoint in CHECKPOINTS:
                        if checkpoint <= row["rounds"]:
                            row[f"{prefix}CoverageAt{checkpoint}"] = 0.5
                    row[prefix + "CountSpread"] = 5
                    row[prefix + "StdDev"] = 2

    def test_same_gender_coverage_and_spread_gates(self):
        self.set_same_court_quality()
        for gender in ("male", "female"):
            for suffix, direction, limit in (
                ("CoverageAuc", -1, 0.03), ("CoverageAt5", -1, 0.03),
                ("CoverageAt10", -1, 0.03), ("CoverageAt15", -1, 0.03),
                ("FinalCoverage", -1, 0.03), ("MinPlayerCoverage", -1, 0.03),
                ("CompletePlayerShare", -1, 0.03),
                ("CountSpread", 1, 1), ("StdDev", 1, 0.25),
            ):
                with self.subTest(gender=gender, suffix=suffix):
                    metric = gender + "SameCourt" + suffix
                    for seed in (11, 23, 37):
                        key = ("odd", seed)
                        self.after[key][metric] = round(self.before[key][metric] + direction * limit, 3)
                    self.assertEqual(quality_regressions(self.before, self.after), [])
                    self.after["odd", 11][metric] += direction * limit
                    failure, = quality_regressions(self.before, self.after)
                    self.assertIn(metric, failure)
                    for seed in (11, 23, 37):
                        key = ("odd", seed)
                        self.after[key][metric] = self.before[key][metric]

    def test_worst_player_coverage_fails_when_other_seeds_improve(self):
        self.set_same_court_quality()
        metric = "femaleSameCourtMinPlayerCoverage"
        self.after["odd", 11][metric] = 0.38
        self.after["odd", 23][metric] = 0.62
        failure, = quality_regressions(self.before, self.after)
        self.assertIn(f"{metric}: seed 11", failure)

    def test_unfinished_completion_cannot_be_offset_by_new_completion(self):
        self.set_same_court_quality()
        completion = "maleSameCourtComplete"
        first_round = "maleSameCourtFirstCompleteRound"
        self.before["odd", 11].update({completion: 1, first_round: 10})
        self.after["odd", 23].update({completion: 1, first_round: 10})
        failures = quality_regressions(self.before, self.after)
        self.assertTrue(any(f"{completion}: lost completion on seeds [11]" in f for f in failures))
        self.assertTrue(any(f"{first_round}: seed 11" in f for f in failures))

    def test_combined_preserves_completion_count_but_allows_seed_changes(self):
        self.set_same_court_quality()
        for data, seed in ((self.before, 11), (self.after, 23)):
            data['odd', seed].update(maleSameCourtComplete=1, maleSameCourtFirstCompleteRound=20)
        self.assertEqual(quality_regressions(self.before, self.after, combined=True), [])
        self.after['odd', 23]['maleSameCourtComplete'] = 0
        errors = quality_regressions(self.before, self.after, combined=True)
        self.assertTrue(any('fewer completed runs' in e for e in errors))

    def test_combined_checks_individual_gender_and_attendance(self):
        self.set_same_court_quality()
        self.after['odd', 11]['femaleSameCourtMinPlayerCoverage'] -= 0.12
        self.after['odd', 23]['femaleSameCourtMinPlayerCoverage'] += 0.12
        self.after['odd', 11]['constrainedAppearanceDeviation'] += 0.01
        for row in self.after.values():
            row['maleSameCourtCoverageAt10'] -= 0.04
            row['femaleSameCourtCoverageAt10'] += 0.04
        errors = quality_regressions(self.before, self.after, combined=True)
        self.assertTrue(any('femaleSameCourtMinPlayerCoverage: seed 11' in e for e in errors))
        self.assertTrue(any('constrainedAppearanceDeviation' in e for e in errors))
        self.assertTrue(any('all scenarios maleSameCourtCoverageAt10' in e for e in errors))

    def test_combined_detects_concentration_and_local_coverage_loss(self):
        before = read_runs(BASELINE.with_name("baseline-2000.jsonl"))
        for row in before.values():
            row["teammateSlotCoverageBottomDecile"] = 0.8
        after = deepcopy(before)
        for (scenario, _), row in after.items():
            if scenario == "odd":
                row["femaleSameCourtCoverageAt10"] -= 0.08
        row = after["odd", 11]
        row["peakNonfixedTeammateCount"] = 20
        row["consecutiveOpponentRepeats"] = 100
        row["sameGenderSlotCoverageBottomDecileAt10"] = 0
        row["teammateSlotCoverageBottomDecile"] = 0.65
        errors = quality_regressions(before, after, combined=True)
        for metric in ("femaleSameCourtCoverageAt10", "peakNonfixedTeammateCount",
                       "consecutiveOpponentRepeats", "sameGenderSlotCoverageBottomDecileAt10",
                       "teammateSlotCoverageBottomDecile"):
            self.assertTrue(any(f"odd {metric}:" in e for e in errors), errors)

    def test_combined_reports_raw_attendance_and_spread_without_blocking(self):
        self.after["odd", 11].update(genderAppearanceGap=5,
                                     appearanceMeanAbsoluteDeviation=3,
                                     maleSameCourtCountSpread=20)
        self.assertEqual(quality_regressions(self.before, self.after, combined=True), [])

    def test_mean_thresholds_allow_equality(self):
        changes = {
            "constrainedAppearanceDeviation": 0.75,
            "genderAppearanceGap": 0.75,
            "mixedMeanAbsoluteDeviation": 0.75,
            "nonfixedMixedMeanAbsoluteDeviation": 0.75,
            "sessionMixedMeanAbsoluteDeviation": 0.75,
            "repeatedQuartets": 9,
        }
        # Use exact decimals so this fixture lands precisely on each threshold.
        for key in (("odd", 11), ("odd", 23), ("odd", 37)):
            for metric in changes:
                self.before[key][metric] = 0
                self.after[key][metric] = 0
        for metric, increase in changes.items():
            self.after["odd", 11][metric] = increase
        self.assertEqual(quality_regressions(self.before, self.after), [])
        for metric in changes:
            self.after["odd", 11][metric] += 1
        self.assertEqual(len(quality_regressions(self.before, self.after)), len(changes))

    def test_relative_diversity_threshold(self):
        for seed in (11, 23, 37):
            for metric in ("uniqueTeammatePairs", "uniqueOpponentPairs"):
                self.before["odd", seed][metric] = 100
                self.after["odd", seed][metric] = 90
        self.assertEqual(quality_regressions(self.before, self.after), [])
        for metric in ("uniqueTeammatePairs", "uniqueOpponentPairs"):
            self.after["odd", 11][metric] = 89
        self.assertEqual(len(quality_regressions(self.before, self.after)), 2)

    def test_fixed_pair_success_rate_counts_missing_opportunities(self):
        for seed in (11, 23, 37):
            before = self.before["mixed", seed]
            before.update(mixedFixedPairSuccesses=20, mixedFixedPairOpportunities=20)
            after = self.after["mixed", seed]
            after.update(mixedFixedPairSuccesses=19, mixedFixedPairOpportunities=19)
        self.assertEqual(quality_regressions(self.before, self.after), [])
        self.after["mixed", 11].update(
            mixedFixedPairSuccesses=0, mixedFixedPairOpportunities=0
        )
        failure, = quality_regressions(self.before, self.after)
        self.assertIn("success rate", failure)

    def test_missing_runs_and_metrics_fail(self):
        self.after.pop(("odd", 11))
        with self.assertRaisesRegex(ValueError, "Unmatched runs"):
            quality_regressions(self.before, self.after)
        del self.before["odd", 23]["maxRestStreak"]
        del self.after["odd", 23]["maxRestStreak"]
        with self.assertRaisesRegex(ValueError, "missing quality metrics"):
            quality_regressions(self.before, self.after)

    def test_invalid_fixed_pair_counts_fail(self):
        self.after["mixed", 11]["mixedFixedPairSuccesses"] = 1000
        with self.assertRaisesRegex(ValueError, "successes exceed opportunities"):
            quality_regressions(self.before, self.after)

    def test_cli_fails_on_quality_regression_and_malformed_input(self):
        self.after["odd", 11]["consecutiveRestEvents"] += 1
        with TemporaryDirectory() as directory:
            candidate = Path(directory) / "candidate.jsonl"
            candidate.write_text("\n".join(
                json.dumps(dict(row, scenario=scenario, seed=seed))
                for (scenario, seed), row in self.after.items()
            ))
            command = [
                sys.executable, str(Path(__file__).with_name("compare_match_quality.py")),
                str(BASELINE), str(candidate), "--check-quality",
            ]
            result = subprocess.run(command, capture_output=True, text=True)
            self.assertEqual(result.returncode, 1)
            self.assertIn("consecutiveRestEvents", result.stderr)
            with candidate.open("a") as output:
                output.write("\n{invalid}")
            result = subprocess.run(command, capture_output=True, text=True)
            self.assertEqual(result.returncode, 2)


if __name__ == "__main__":
    unittest.main()
