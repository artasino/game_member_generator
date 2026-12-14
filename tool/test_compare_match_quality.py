"""Regression checks for the match-quality comparator."""

from copy import deepcopy
import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest

from compare_match_quality import (
    PLAYER_COVERAGE_METRICS, SAME_COURT_METRICS, metric_mean, quality_regressions, read_runs,
)


BASELINE = Path(__file__).resolve().parents[1] / "test/benchmark/baseline.jsonl"


class QualityComparisonTest(unittest.TestCase):
    def setUp(self):
        self.before = read_runs(BASELINE)
        self.after = deepcopy(self.before)

    def test_complete_same_court_extension_against_legacy_baseline(self):
        for row in self.after.values():
            row.update(dict.fromkeys(SAME_COURT_METRICS, 0))
        self.assertEqual(quality_regressions(self.before, self.after), [])
        del next(iter(self.after.values()))["allSameCourtStdDev"]
        with self.assertRaisesRegex(ValueError, "Differing metrics"):
            quality_regressions(self.before, self.after)

    def test_player_coverage_extension_against_both_baselines(self):
        for row in self.after.values():
            row.update(dict.fromkeys(SAME_COURT_METRICS | PLAYER_COVERAGE_METRICS, 0))
        self.assertEqual(quality_regressions(self.before, self.after), [])
        for row in self.before.values():
            row.update(dict.fromkeys(SAME_COURT_METRICS, 0))
        self.assertEqual(quality_regressions(self.before, self.after), [])
        del next(iter(self.after.values()))["allSameCourtMinPlayerCoverage"]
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
