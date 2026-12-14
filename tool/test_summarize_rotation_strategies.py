import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest

from summarize_rotation_strategies import matched_groups, read_runs, summarize


def sample(seed, strategy, accepted=0):
    return {
        "scenario": "odd", "strategy": strategy, "seed": seed, "rounds": 30,
        "offers": 3, "acceptedOffers": accepted,
        "additionalRestEvents": accepted,
        "additionalRestsByPlayer": {"m0": accepted} if accepted else {},
        "maxAdditionalRestStreak": 2 if accepted else 0,
        "courts": {"maleDoubles": 90},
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
        self.assertIn('odd\teveryThird\t2\tadditional rests by player (sum)\t\t{"m0": 2}',
                      output.getvalue())

    def test_rejects_unmatched_seeds(self):
        rows = [sample(11, strategy) for strategy in ("normal", "always", "everyThird")]
        runs = {(row["scenario"], row["seed"], row["strategy"]): row for row in rows}
        partial = {key: row for key, row in runs.items() if key[-1] != "always"}
        with self.assertRaisesRegex(ValueError, "Missing always run"):
            matched_groups(partial)
        with self.assertRaisesRegex(ValueError, "Unmatched runs"):
            matched_groups(runs, partial)


if __name__ == "__main__":
    unittest.main()
