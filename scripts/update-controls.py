#!/usr/bin/env python3
"""Generate or check controls_alarm.txt, the FHEM update source for testers."""
import argparse
import re
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FILES = ("FHEM/95_Alarm.pm", "www/pgm2/alarm.js")
CONTROLS = "controls_alarm.txt"
ENTRY = re.compile(r"UPD (\d{4}-\d\d-\d\d_\d\d:\d\d:\d\d) (\d+) (\S+)\n")


def entries(contents, now):
    """All files get the same timestamp, so FHEM always fetches them together."""
    return "".join(f"UPD {now:%Y-%m-%d_%H:%M:%S} {len(contents[path])} {path}\n" for path in FILES)


def check(contents, controls, base_contents=None, base_controls=None):
    """Return an error message, or None if the entries are valid."""
    current = ENTRY.findall(controls)
    if ENTRY.sub("", controls) or [path for _, _, path in current] != list(FILES):
        return f"{CONTROLS} must contain exactly one entry each for {' and '.join(FILES)}"
    previous = {path: time for time, _, path in ENTRY.findall(base_controls or "")}
    for time, size, path in current:
        if int(size) != len(contents[path]):
            return f"{CONTROLS} lists {size} bytes, {path} has {len(contents[path])}"
        if path in previous and contents[path] != base_contents[path] and time <= previous[path]:
            return f"{path} changed, but the timestamp in {CONTROLS} is not newer"
    return None


def git_file(ref, path):
    """Return a file from a Git revision, or None if it does not exist there."""
    subprocess.check_output(["git", "rev-parse", "--verify", f"{ref}^{{commit}}"], cwd=ROOT)
    if not subprocess.check_output(["git", "ls-tree", ref, "--", path], cwd=ROOT):
        return None
    return subprocess.check_output(["git", "show", f"{ref}:{path}"], cwd=ROOT)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Check only, write nothing")
    parser.add_argument("--base", help="With --check: Git revision to compare the timestamp with")
    args = parser.parse_args()
    if args.base and not args.check:
        parser.error("--base requires --check")
    contents = {path: (ROOT / path).read_bytes() for path in FILES}
    for path, data in contents.items():
        if b"\r\n" in data:
            sys.exit(f"{path} has CRLF line endings, but GitHub serves LF: check it out again")
    if not args.check:
        (ROOT / CONTROLS).write_bytes(entries(contents, datetime.now(timezone.utc)).encode())
        return
    base = ({path: git_file(args.base, path) for path in FILES}, git_file(args.base, CONTROLS)) if args.base else (None, None)
    error = check(contents, (ROOT / CONTROLS).read_bytes().decode(),
                  base[0], base[1].decode() if base[1] else None)
    if error:
        sys.exit(f"{error}. Run: python3 scripts/update-controls.py")


if __name__ == "__main__":
    main()
