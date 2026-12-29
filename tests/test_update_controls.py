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


PM, JS = controls.FILES


class ControlsEntries(unittest.TestCase):
    def test_format_and_byte_size(self):
        data = {PM: "\ufeffä\n".encode(), JS: b"abc"}
        text = controls.entries(data, OLD)
        self.assertEqual(text, "UPD 2026-01-02_03:04:05 6 FHEM/95_Alarm.pm\n"
                               "UPD 2026-01-02_03:04:05 3 www/pgm2/alarm.js\n")
        self.assertIsNone(controls.check(data, text))

    def test_wrong_size(self):
        text = controls.entries({PM: b"abc", JS: b"ab"}, OLD)
        self.assertIn("alarm.js has 3", controls.check({PM: b"abc", JS: b"abc"}, text))

    def test_exactly_module_and_alarm_js_are_listed(self):
        data = {PM: b"abc", JS: b"abc"}
        text = controls.entries(data, OLD)
        only_module = text.splitlines(True)[0]
        for bad in ("", only_module, text + only_module, text + "UPD 2026-01-02_03:04:05 1 other\n", "DIR x\n" + text):
            self.assertIn("exactly one entry", controls.check(data, bad))

    def test_same_size_change_needs_newer_timestamp(self):
        data = {PM: b"abc", JS: b"abc"}
        old = controls.entries(data, OLD)
        for path in controls.FILES:
            changed = {**data, path: b"abd"}
            self.assertIn(f"{path} changed", controls.check(changed, old, data, old))
            self.assertIsNone(controls.check(changed, controls.entries(changed, NEW), data, old))

    def test_unchanged_files_keep_entries(self):
        data = {PM: b"abc", JS: b"abc"}
        old = controls.entries(data, OLD)
        self.assertIsNone(controls.check(data, old, data, old))


class ChangedFile(unittest.TestCase):
    def test_update_shows_all_lines(self):
        lines = (controls.ROOT / "CHANGED").read_bytes().decode("ascii").splitlines()
        self.assertNotIn("", lines)
        self.assertLessEqual(max(map(len, lines)), 80)
        self.assertLessEqual(len([line for line in lines if not line.startswith("#")]), 25)


if __name__ == "__main__":
    unittest.main()
