"""Tests for the FHEM update source for testers; no network access."""
import importlib.util
import unittest
from datetime import datetime
from pathlib import Path

spec = importlib.util.spec_from_file_location(
    "update_controls", Path(__file__).resolve().parents[1] / "scripts" / "update-controls.py"
)
controls = importlib.util.module_from_spec(spec)
spec.loader.exec_module(controls)

OLD = datetime(2026, 1, 2, 3, 4, 5)
NEW = datetime(2026, 1, 2, 3, 4, 6)


class ControlsEntry(unittest.TestCase):
    def test_format_and_byte_size(self):
        data = "\ufeffä\n".encode()
        text = controls.entry(data, OLD)
        self.assertEqual(text, "UPD 2026-01-02_03:04:05 6 FHEM/95_Alarm.pm\n")
        self.assertIsNone(controls.check(data, text))

    def test_wrong_size(self):
        self.assertIn("bytes", controls.check(b"abc", controls.entry(b"ab", OLD)))

    def test_only_the_module_is_listed(self):
        text = controls.entry(b"abc", OLD)
        for bad in ("", text + "UPD 2026-01-02_03:04:05 1 www/pgm2/alarm.js\n", "DIR x\n" + text):
            self.assertIn("exactly one entry", controls.check(b"abc", bad))

    def test_same_size_change_needs_newer_timestamp(self):
        old = controls.entry(b"abc", OLD)
        self.assertIn("not newer", controls.check(b"abd", old, b"abc", old))
        self.assertIsNone(controls.check(b"abd", controls.entry(b"abd", NEW), b"abc", old))

    def test_unchanged_module_keeps_entry(self):
        old = controls.entry(b"abc", OLD)
        self.assertIsNone(controls.check(b"abc", old, b"abc", old))


class ChangedFile(unittest.TestCase):
    def test_update_shows_all_lines(self):
        lines = (controls.ROOT / "CHANGED").read_bytes().decode("ascii").splitlines()
        self.assertNotIn("", lines)
        self.assertLessEqual(max(map(len, lines)), 80)
        self.assertLessEqual(len([line for line in lines if not line.startswith("#")]), 25)


if __name__ == "__main__":
    unittest.main()
