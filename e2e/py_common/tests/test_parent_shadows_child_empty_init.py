import importlib
import unittest

import acme
from acme.ttypes import RootInfo


class ParentShadowsChildEmptyInitTest(unittest.TestCase):
    def test_non_empty_parent_init_shadows_child_subpackage_under_empty_policy(self):
        self.assertIsNotNone(acme.__file__)
        root = RootInfo(cluster="prod-1", shard=1)
        self.assertEqual(root.cluster, "prod-1")
        with self.assertRaises(ModuleNotFoundError):
            importlib.import_module("acme.alpha.ttypes")


if __name__ == "__main__":
    unittest.main()
