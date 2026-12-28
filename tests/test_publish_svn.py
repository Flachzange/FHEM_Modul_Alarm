"""Publication helper tests; SVN is a local temporary repository."""
import importlib.util
import io
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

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


@unittest.skipUnless(shutil.which("svn") and shutil.which("svnadmin"), "Subversion is not installed")
class Publication(unittest.TestCase):
    PM = b"\xef\xbb\xbf# original\n# $Id$\nmodule %d\n"
    JS = b"script %d\n"

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)
        self.checkout = self.tmp / "wc"
        subprocess.check_call(["svnadmin", "create", str(self.tmp / "repo")])
        self.url = (self.tmp / "repo").as_uri()
        trunk = self.tmp / "import" / "trunk" / "fhem"
        for path, data in zip(module.FILES, (self.PM % 1, self.JS % 1)):
            (trunk / path).parent.mkdir(parents=True, exist_ok=True)
            (trunk / path).write_bytes(data)
        self.svn("import", str(self.tmp / "import"), self.url, "-m", "import")
        self.svn("checkout", self.url + "/trunk/fhem", str(self.checkout))
        self.git = {"base": (self.PM % 1, self.JS % 1), "both": (self.PM % 2, self.JS % 2), "pm": (self.PM % 2, self.JS % 1)}

    def svn(self, *args):
        return subprocess.check_output(["svn", *args])

    def publish(self, ref, *args):
        argv = ["publish-svn.py", "--checkout", str(self.checkout), "--base-ref", "base", "--ref", ref, *args]
        source = lambda ref, path: self.git[ref][module.FILES.index(path)]
        out = io.TextIOWrapper(io.BytesIO())
        with mock.patch.object(sys, "argv", argv), mock.patch.object(module, "git_source", source), \
                mock.patch.object(sys, "stdout", out):
            module.main()

    def head(self):
        return tuple(self.svn("cat", f"{self.url}/trunk/fhem/{path}") for path in module.FILES)

    def test_both_files_in_one_commit(self):
        self.publish("both")
        self.assertEqual(self.head(), self.git["base"])
        self.publish("both", "--commit", "--message", "test")
        self.assertEqual(self.head(), self.git["both"])
        self.assertEqual(self.svn("info", "--show-item", "revision", self.url).strip(), b"2")

    def test_unchanged_file_is_not_committed(self):
        self.publish("pm")
        self.publish("pm", "--commit", "--message", "test")
        self.assertEqual(self.head(), self.git["pm"])

    def test_nothing_is_staged_if_alarm_js_changed_upstream(self):
        other = self.tmp / "other"
        self.svn("checkout", self.url + "/trunk/fhem", str(other))
        (other / module.FILES[1]).write_bytes(b"upstream\n")
        self.svn("commit", str(other), "-m", "upstream")
        with self.assertRaisesRegex(ValueError, "alarm.js differs from the Git baseline"):
            self.publish("both")
        self.assertEqual((self.checkout / module.FILES[0]).read_bytes(), self.PM % 1)

    def test_commit_requires_both_staged_files(self):
        self.publish("both")
        self.svn("revert", str(self.checkout / module.FILES[1]))
        with self.assertRaisesRegex(ValueError, "alarm.js is not staged"):
            self.publish("both", "--commit", "--message", "test")
        self.assertEqual(self.head(), self.git["base"])


if __name__ == "__main__":
    unittest.main()
