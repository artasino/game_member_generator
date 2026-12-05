"""Compare the structured output from two matchmaking benchmark runs."""

import argparse
import json
from pathlib import Path


def read_measurements(path):
    records = {}
    for line in path.read_text().splitlines():
        _, marker, data = line.partition("MATCHMAKING_BENCHMARK ")
        if marker:
            record = json.loads(data)
            key = (record.pop("scenario"), record.pop("seed"), record.pop("iterations"))
            if key in records:
                raise ValueError(f"{path}: duplicate measurement for {key}")
            records[key] = record
    return records


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    args = parser.parse_args()

    try:
        before = read_measurements(args.before)
        after = read_measurements(args.after)
        if not before or before.keys() != after.keys():
            raise ValueError("Both runs must contain the same scenarios, seeds and budgets.")
        if any(before[key].keys() != after[key].keys() for key in before):
            raise ValueError("Both runs must report the same metrics.")
    except (OSError, ValueError, KeyError) as error:
        parser.error(str(error))

    print("scenario\tseed\titerations\tmetric\tbefore\tafter\tdelta")
    for (scenario, seed, budget), metrics in sorted(before.items()):
        for metric, value in metrics.items():
            updated = after[(scenario, seed, budget)][metric]
            print(f"{scenario}\t{seed}\t{budget}\t{metric}\t{value}\t{updated}\t{updated - value:g}")


if __name__ == "__main__":
    main()
