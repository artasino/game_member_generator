"""Bundle published GitHub release notes into the Web changelog."""

import json
import re
import sys
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo


def version_number(tag):
    # The first public release was tagged v1.0,0.
    if tag == "v1.0,0":
        tag = "v1.0.0"
    match = re.fullmatch(r"v?(\d+)\.(\d+)\.(\d+)", tag)
    return tuple(map(int, match.groups())) if match else None


def release_changes(body):
    lines = (body or "").splitlines()
    for heading in ("変更概要", "What's Changed"):
        marker = re.compile(r"^#{1,6}\s+" + re.escape(heading) + r"\s*$")
        start = next((i for i, line in enumerate(lines) if marker.match(line)), None)
        if start is not None:
            section = []
            for line in lines[start + 1:]:
                if re.match(r"^#{1,6}\s", line):
                    break
                section.append(line)
            lines = section
            break

    changes = []
    for line in lines:
        bullet = re.match(r"^\s*[-*+]\s+(.+)$", line)
        if not bullet:
            continue
        change = re.sub(
            r"\s+by @\S+ in https://github\.com/\S+/pull/\d+\s*$",
            "",
            bullet[1],
        ).strip()
        if change and change not in changes:
            changes.append(change)
    return changes


def build_changelog(version, bundled, releases):
    current = version_number(version)
    if current is None:
        raise ValueError(f"Invalid build version: {version}")

    notes = {}
    for entry in bundled:
        number = version_number(entry["version"])
        if number is not None and number <= current:
            notes[number] = entry

    published = set()
    for release in releases:
        number = version_number(release["tag_name"])
        if (number is None or number > current or release["draft"] or
                release["prerelease"] or not release["published_at"] or number in published):
            continue
        changes = release_changes(release["body"])
        if not changes:
            continue
        date = datetime.fromisoformat(release["published_at"].replace("Z", "+00:00"))
        notes[number] = {
            "version": ".".join(map(str, number)),
            "date": date.astimezone(ZoneInfo("Asia/Tokyo")).strftime("%Y/%m/%d"),
            "changes": changes,
        }
        published.add(number)
    return [notes[number] for number in sorted(notes, reverse=True)]


def main(version, releases_file):
    changelog = Path("assets/changelog.json")
    bundled = json.loads(changelog.read_text(encoding="utf-8"))
    with Path(releases_file).open(encoding="utf-8") as source:
        notes = build_changelog(version, bundled, (json.loads(line) for line in source))
    changelog.write_text(
        json.dumps(notes, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )


if __name__ == "__main__":
    main(*sys.argv[1:])
