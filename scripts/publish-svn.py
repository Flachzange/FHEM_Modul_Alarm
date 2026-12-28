#!/usr/bin/env python3
"""Stage an approved Git revision in the official FHEM SVN working copy."""
import argparse
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODULE = "FHEM/95_Alarm.pm"
REL_URL = "^/trunk/fhem/" + MODULE
ID = re.compile(rb"(?m)^# \$Id(?::[^\r\n]*?)?\$$")


def run(*args, cwd=None):
    return subprocess.check_output(args, cwd=cwd)


def normalized(data):
    return ID.sub(b"# $Id$", data.replace(b"\r\n", b"\n"))


def working_bytes(source, original):
    """Preserve checkout line endings and the SVN-expanded keyword."""
    data = normalized(source)
    old_id = ID.search(original.replace(b"\r\n", b"\n"))
    if old_id:
        data = ID.sub(lambda _: old_id.group(), data)
    return data.replace(b"\n", b"\r\n") if b"\r\n" in original else data


def file_status(target):
    doc = ET.fromstring(run("svn", "status", "--xml", str(target)))
    entries = doc.findall(".//wc-status")
    if len(entries) > 1:
        raise ValueError("Unexpected SVN status")
    if not entries:
        return "normal"
    status = entries[0]
    if status.get("props") not in ("none", "normal") or status.get("tree-conflicted") == "true":
        raise ValueError("SVN properties or tree conflict: resolve manually")
    return status.get("item")


def git_source(ref):
    return run("git", "show", f"{ref}:{MODULE}", cwd=ROOT)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--checkout", required=True, type=Path, help="FHEM trunk working copy")
    parser.add_argument("--base-ref", required=True, help="Git revision matching published SVN source (normally origin/main)")
    parser.add_argument("--ref", default="HEAD", help="Approved Git revision to publish")
    parser.add_argument("--commit", action="store_true", help="Commit previously staged module after explicit approval")
    parser.add_argument("--message", help="English SVN commit message")
    args = parser.parse_args()
    if args.commit and not args.message:
        parser.error("--commit requires --message")
    if args.message and not args.commit:
        parser.error("--message is only used with --commit")

    target = args.checkout.resolve() / MODULE
    if not target.is_file():
        raise ValueError("Expected module in existing SVN working copy")
    rel_url = run("svn", "info", "--show-item", "relative-url", str(target)).decode().strip()
    if rel_url != REL_URL:
        raise ValueError(f"Unexpected SVN repository path: {rel_url}")
    # Published main and development testing may have diverged. The SVN HEAD
    # content comparison below is the authoritative publication guard.
    base, source = git_source(args.base_ref), git_source(args.ref)
    if not source.startswith(b"\xef\xbb\xbf") or not ID.search(normalized(source)):
        raise ValueError("Git source must preserve UTF-8 BOM and SVN Id keyword")
    source.decode("utf-8-sig")

    status = file_status(target)
    if not args.commit:
        if status != "normal":
            raise ValueError("SVN module is not clean; do not overwrite local edits")
        sys.stdout.buffer.write(run("svn", "update", str(target)))
        if file_status(target) != "normal":
            raise ValueError("SVN update did not leave a clean module")
    elif status != "modified":
        raise ValueError("No staged SVN module modification; run without --commit first")

    upstream = run("svn", "cat", "-r", "HEAD", str(target))
    if normalized(upstream) != normalized(base):
        raise ValueError("SVN HEAD differs from the Git baseline; reconcile upstream first")
    current = target.read_bytes()
    if not args.commit:
        if normalized(current) != normalized(base):
            raise ValueError("SVN working copy differs from the Git baseline")
        if normalized(source) == normalized(base):
            print("No module changes to publish.")
            return
        target.write_bytes(working_bytes(source, current))
    elif normalized(current) != normalized(source):
        raise ValueError("Staged SVN file differs from the approved Git revision")

    sys.stdout.buffer.write(run("svn", "diff", str(target)))
    if args.commit:
        sys.stdout.flush()
        sys.stdout.buffer.write(run("svn", "commit", str(target), "-m", args.message))
    else:
        print("\nPrepared only. Review the diff before approving the separate commit step.")
        print("Review CHANGED and commandref as applicable before publication.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError, ET.ParseError) as error:
        print(f"Stopped: {error}", file=sys.stderr)
        sys.exit(1)
