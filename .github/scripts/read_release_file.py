"""Read the release file: print its tag, and write its notes to a file.

The tag is the first line of the form "# vMAJOR.MINOR.PATCH".
The notes are the lines after it.
"""

import re
import sys
from pathlib import Path


def read_release(text):
    lines = text.splitlines()
    for i, line in enumerate(lines):
        match = re.fullmatch(r"#\s+(v\d+\.\d+\.\d+)\s*", line)
        if match:
            notes = "\n".join(lines[i + 1:]).strip() + "\n"
            if not re.search(r"^\s*[-*+]\s+\S", notes, re.MULTILINE):
                raise ValueError("The release notes have no bullet points.")
            return match[1], notes
    raise ValueError('No "# vMAJOR.MINOR.PATCH" line in the release file.')


def main(release_file, notes_file):
    tag, notes = read_release(Path(release_file).read_text(encoding="utf-8"))
    Path(notes_file).write_text(notes, encoding="utf-8")
    print(tag)


if __name__ == "__main__":
    main(*sys.argv[1:])
