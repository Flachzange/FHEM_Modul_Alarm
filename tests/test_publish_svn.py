"""Focused publication helper tests; no live SVN connection."""
import importlib.util
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location(
    "publish_svn", Path(__file__).resolve().parents[1] / "scripts" / "publish-svn.py"
)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class PublicationBytes(unittest.TestCase):
    def test_svn_keyword_and_eol(self):
        raw = b"\xef\xbb\xbf# original\n# $Id$\n"
        checkout = b"\xef\xbb\xbf# original\r\n# $Id: 95_Alarm.pm 17344 old $\r\n"
        self.assertEqual(module.normalized(checkout), raw)
        self.assertEqual(module.working_bytes(raw, checkout), checkout)

    def test_module_change_is_not_hidden(self):
        raw = b"# $Id$\nmy $value = 1;\n"
        changed = b"# $Id: old $\r\nmy $value = 2;\r\n"
        self.assertNotEqual(module.normalized(raw), module.normalized(changed))

    def test_no_bom_added_or_removed(self):
        source = b"\xef\xbb\xbf# $Id$\n"
        self.assertEqual(module.working_bytes(source, source), source)
        self.assertNotEqual(module.normalized(source), module.normalized(source[3:]))


if __name__ == "__main__":
    unittest.main()
