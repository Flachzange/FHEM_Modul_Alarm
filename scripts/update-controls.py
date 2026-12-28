#!/usr/bin/env python3
"""Generate or check controls_alarm.txt, the FHEM update source for testers."""
import argparse
import re
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODULE = "FHEM/95_Alarm.pm"
CONTROLS = "controls_alarm.txt"
ENTRY = re.compile(r"UPD (\d{4}-\d\d-\d\d_\d\d:\d\d:\d\d) (\d+) " + re.escape(MODULE) + r"\n")


def entry(module, now):
    return f"UPD {now:%Y-%m-%d_%H:%M:%S} {len(module)} {MODULE}\n"


def check(module, controls, base_module=None, base_controls=None):
    """Return an error message, or None if the entry is valid."""
    current = ENTRY.fullmatch(controls)
    if not current:
        return f"{CONTROLS} must contain exactly one entry for {MODULE}"
    if int(current[2]) != len(module):
        return f"{CONTROLS} lists {current[2]} bytes, {MODULE} has {len(module)}"
    previous = ENTRY.fullmatch(base_controls or "")
    if previous and module != base_module and current[1] <= previous[1]:
        return f"{MODULE} changed, but the timestamp in {CONTROLS} is not newer"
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
    module = (ROOT / MODULE).read_bytes()
    if b"\r\n" in module:
        sys.exit(f"{MODULE} has CRLF line endings, but GitHub serves LF: check it out again")
    if not args.check:
        (ROOT / CONTROLS).write_bytes(entry(module, datetime.now(timezone.utc)).encode())
        return
    base = (git_file(args.base, MODULE), git_file(args.base, CONTROLS)) if args.base else (None, None)
    error = check(module, (ROOT / CONTROLS).read_bytes().decode(),
                  base[0], base[1].decode() if base[1] else None)
    if error:
        sys.exit(f"{error}. Run: python3 scripts/update-controls.py")


if __name__ == "__main__":
    main()
