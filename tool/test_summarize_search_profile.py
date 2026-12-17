import unittest

from summarize_search_profile import summarize


class ProfileTest(unittest.TestCase):
    def test_round_latency_and_search_counts_have_different_denominators(self):
        search = ('Shell: SEARCH_PROFILE {"iterations":10,"bestIteration":4,'
                  '"improvements":2,"unchangedCourts":5,"cachedCourts":2,'
                  '"evaluatedCourts":3,"reusedAttendance":8}')
        report = summarize([search, search, "ROUND_US 5000", search, "ROUND_US 1000"])
        self.assertEqual(report["rounds"], 2)
        self.assertEqual(report["searches"], 3)
        self.assertEqual(report["median_ms"], 3)
        self.assertEqual(report["p95_ms"], 5)
        self.assertEqual(report["court_reuse_rate"], .7)
        self.assertEqual(report["improvements_per_iteration"], .2)
