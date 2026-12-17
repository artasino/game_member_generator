import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest

from summarize_rotation_strategies import OFFER_METRICS, check_quality, matched_groups, read_runs, summarize


def sample(seed, strategy, accepted=0):
    return {
        "scenario": "odd", "strategy": strategy, "seed": seed, "rounds": 30,
        "offers": 3, "acceptedOffers": accepted,
        "additionalRestEvents": accepted,
        "additionalRestsByPlayer": {"m0": accepted} if accepted else {},
        "maxAdditionalRestStreak": 2 if accepted else 0,
        "courts": {"maleDoubles": 90},
    }


def odd_runs():
    return {
        ("odd", 11, strategy): {
            **sample(11, strategy, accepted),
            "offers": offers,
            "femaleSameCourtCoverageAuc": 0.5,
            "femaleSameCourtFinalCoverage": 0.6,
            "femaleSameCourtMinPlayerCoverage": 0.4,
        }
        for strategy, offers, accepted in (
            ("normal", 7, 0),
            ("always", 3, 3),
            ("everyThird", 7, 2),
            ("decline", 1, 0),
        )
    }


class StrategySummaryTest(unittest.TestCase):
    def test_matches_shuffled_seeds_and_summarizes_rest_burden(self):
        rows = [sample(seed, strategy, accepted)
                for seed in (23, 11)
                for strategy, accepted in (("always", 3), ("everyThird", 1), ("normal", 0))]
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "benchmark.log"
            path.write_text("00:00 +0: odd seed=23 strategy=always\n"
                            + "\n".join(map(json.dumps, rows))
                            + "\n00:00 +6: All tests passed!\n")
            runs = read_runs(path)
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            summarize(runs)
        self.assertIn("odd\talways\t2\tacceptedOffers\t0\t3\t+3", output.getvalue())
        self.assertIn("odd\talways\t2\trepeatedAdditionalRestEvents\t0\t2\t+2", output.getvalue())
        self.assertIn("odd\teveryThird\t2\trepeatedAdditionalRestEvents\t0\t0\t+0", output.getvalue())
        self.assertIn('odd\teveryThird\t2\tadditional rests by player (sum)\t\t{"m0": 2}',
                      output.getvalue())

    def test_sums_offer_metrics_even_when_all_offers_are_declined(self):
        runs = {
            (scenario, seed, strategy): dict(row, seed=seed)
            for (scenario, _, strategy), row in odd_runs().items()
            for seed in (11, 23)
        }
        for key, row in runs.items():
            totals = (2, 4, 2, 3, 2, -1, 1) if key[-1] == "decline" else (0,) * 7
            row.update(zip(OFFER_METRICS, totals))
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "benchmark.log"
            path.write_text("\n".join(map(json.dumps, runs.values())))
            parsed = read_runs(path)
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            summarize(parsed)
        self.assertIn("odd\tdecline\t2\tofferedNewSameCourtPairsDelta (sum)\t0\t4\t+4",
                      output.getvalue())
        self.assertIn("odd\tdecline\t2\tofferedNewTeammatePairsDelta (sum)\t0\t-2\t-2",
                      output.getvalue())
        self.assertIn("odd\tdecline\t2\tofferedAdditionalRestEvents (sum)\t0\t2\t+2",
                      output.getvalue())

    def test_rejects_unmatched_seeds(self):
        rows = [sample(11, strategy) for strategy in ("normal", "always", "everyThird")]
        runs = {(row["scenario"], row["seed"], row["strategy"]): row for row in rows}
        partial = {key: row for key, row in runs.items() if key[-1] != "always"}
        with self.assertRaisesRegex(ValueError, "Missing always run"):
            matched_groups(partial)
        with self.assertRaisesRegex(ValueError, "Unmatched runs"):
            matched_groups(runs, partial)


    def test_checks_quality_with_decline_and_legacy_logs(self):
        runs = odd_runs()
        check_quality(runs)
        del runs["odd", 11, "decline"]
        check_quality(runs)

    def test_rejects_partial_decline_logs(self):
        runs = odd_runs()
        for (scenario, _, strategy), row in odd_runs().items():
            if strategy != "decline":
                runs[scenario, 23, strategy] = dict(row, seed=23)
        with self.assertRaisesRegex(ValueError, "Missing decline run"):
            matched_groups(runs)

    def test_checks_offer_loss_coverage_and_excessive_rest(self):
        runs = odd_runs()
        runs["odd", 11, "always"].update(offers=0, acceptedOffers=0)
        runs["odd", 11, "everyThird"].update(
            femaleSameCourtCoverageAuc=0.4, maxAdditionalRestStreak=5,
        )
        with self.assertRaises(ValueError) as error:
            check_quality(runs)
        self.assertIn("strategy=always: no accepted offers", str(error.exception))
        self.assertIn("femaleSameCourtCoverageAuc fell", str(error.exception))
        self.assertIn("excessive additional rests", str(error.exception))


if __name__ == "__main__":
    unittest.main()
