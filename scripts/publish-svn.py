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
FILES = (MODULE, "www/pgm2/alarm.js")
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


def git_source(ref, path):
    return run("git", "show", f"{ref}:{path}", cwd=ROOT)


def validate(path, source):
    source.decode("utf-8-sig")
    if path == MODULE and (not source.startswith(b"\xef\xbb\xbf") or not ID.search(normalized(source))):
        raise ValueError("Git source must preserve UTF-8 BOM and SVN Id keyword")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--checkout", required=True, type=Path, help="FHEM trunk working copy")
    parser.add_argument("--base-ref", required=True, help="Git revision matching published SVN source (normally origin/main)")
    parser.add_argument("--ref", default="HEAD", help="Approved Git revision to publish")
    parser.add_argument("--commit", action="store_true", help="Commit previously staged files after explicit approval")
    parser.add_argument("--message", help="English SVN commit message")
    args = parser.parse_args()
    if args.commit and not args.message:
        parser.error("--commit requires --message")
    if args.message and not args.commit:
        parser.error("--message is only used with --commit")

    # Check every file before writing any: module and alarm.js belong together
    # and are published in one SVN commit.
    changed = {}
    for path in FILES:
        target = args.checkout.resolve() / path
        if not target.is_file():
            raise ValueError(f"Expected {path} in existing SVN working copy")
        rel_url = run("svn", "info", "--show-item", "relative-url", str(target)).decode().strip()
        if rel_url != "^/trunk/fhem/" + path:
            raise ValueError(f"Unexpected SVN repository path: {rel_url}")
        # Published main and development testing may have diverged. The SVN HEAD
        # content comparison below is the authoritative publication guard.
        base, source = git_source(args.base_ref, path), git_source(args.ref, path)
        validate(path, source)
        differs = normalized(source) != normalized(base)

        status = file_status(target)
        if not args.commit:
            if status != "normal":
                raise ValueError(f"{path} is not clean in SVN; do not overwrite local edits")
            sys.stdout.buffer.write(run("svn", "update", str(target)))
            if file_status(target) != "normal":
                raise ValueError(f"SVN update did not leave a clean {path}")
        elif status != ("modified" if differs else "normal"):
            raise ValueError(f"{path} is not staged as expected; run without --commit first")

        upstream = run("svn", "cat", "-r", "HEAD", str(target))
        if normalized(upstream) != normalized(base):
            raise ValueError(f"SVN HEAD of {path} differs from the Git baseline; reconcile upstream first")
        current = target.read_bytes()
        if normalized(current) != normalized(source if args.commit else base):
            raise ValueError(f"SVN working copy of {path} differs from the "
                             + ("approved Git revision" if args.commit else "Git baseline"))
        if differs:
            changed[target] = working_bytes(source, current)

    if not changed:
        print("No changes to publish.")
        return
    if not args.commit:
        for target, data in changed.items():
            target.write_bytes(data)

    targets = [str(target) for target in changed]
    sys.stdout.buffer.write(run("svn", "diff", *targets))
    if args.commit:
        sys.stdout.flush()
        sys.stdout.buffer.write(run("svn", "commit", *targets, "-m", args.message))
    else:
        print("\nPrepared only. Review the diff before approving the separate commit step.")
        print("Review CHANGED and commandref as applicable before publication.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError, ET.ParseError) as error:
        print(f"Stopped: {error}", file=sys.stderr)
        sys.exit(1)
