"""Report search work separately from round latency in a Flutter benchmark log."""

import json
import math
import sys
from pathlib import Path
from statistics import median


def summarize(lines):
    searches = []
    times = []
    for line in lines:
        if "SEARCH_PROFILE {" in line:
            searches.append(json.loads(line.split("SEARCH_PROFILE ", 1)[1]))
        elif line.startswith("ROUND_US "):
            times.append(int(line.split()[1]) / 1000)
    if not searches or not times:
        raise ValueError("Run the benchmark with --dart-define=SEARCH_PROFILE=true")

    def total(key):
        return sum(row[key] for row in searches)

    iterations = total("iterations")
    unchanged = total("unchangedCourts")
    hits = total("cachedCourts")
    computed = total("evaluatedCourts")
    courts = unchanged + hits + computed
    return {
        "rounds": len(times),
        "median_ms": median(times),
        "p95_ms": sorted(times)[math.ceil(len(times) * .95) - 1],
        "searches": len(searches),
        "median_best_iteration": median(s["bestIteration"] for s in searches),
        "improvements_per_iteration": total("improvements") / iterations if iterations else None,
        "attendance_reuses": total("reusedAttendance"),
        "unchanged_courts": unchanged,
        "cache_hits": hits,
        "evaluated_courts": computed,
        "court_reuse_rate": (unchanged + hits) / courts if courts else None,
    }


if __name__ == "__main__":
    print(json.dumps(summarize(Path(sys.argv[1]).read_text().splitlines()), indent=2))
