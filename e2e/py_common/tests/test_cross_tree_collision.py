import unittest

from acme.dup.constants import ORIGIN
from acme.dup.ttypes import DupRecord


class CrossTreeCollisionTest(unittest.TestCase):
    def test_first_sys_path_entry_wins_across_separate_trees(self):
        self.assertEqual(ORIGIN, "from_a")
        rec = DupRecord(label="ok")
        self.assertEqual(rec.label, "ok")


if __name__ == "__main__":
    unittest.main()
