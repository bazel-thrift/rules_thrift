import os
import unittest

import synth.greeting.ttypes as greeting_ttypes
from synth.greeting.ttypes import Greeting


class InlineCustomModeTest(unittest.TestCase):
    def test_inline_mode_stages_py_and_pyi_side_by_side(self):
        g = Greeting(message="inline")
        self.assertEqual(g.message, "inline")
        pkg_dir = os.path.dirname(greeting_ttypes.__file__)
        entries = os.listdir(pkg_dir)
        self.assertIn("ttypes.py", entries)
        self.assertIn("ttypes.pyi", entries)


if __name__ == "__main__":
    unittest.main()
