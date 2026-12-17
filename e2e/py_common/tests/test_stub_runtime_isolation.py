import os
import sys
import unittest

import synth.greeting.ttypes as greeting_ttypes
from synth.greeting.ttypes import Greeting


class StubRuntimeIsolationTest(unittest.TestCase):
    def test_runtime_import_excludes_pyi_files_and_pyi_sys_path(self):
        g = Greeting(message="hi")
        self.assertEqual(g.message, "hi")
        pkg_dir = os.path.dirname(greeting_ttypes.__file__)
        entries = os.listdir(pkg_dir)
        self.assertIn("ttypes.py", entries)
        self.assertFalse(any(name.endswith(".pyi") for name in entries), entries)
        self.assertFalse(any(path.endswith("/pyi") for path in sys.path), sys.path)


if __name__ == "__main__":
    unittest.main()
