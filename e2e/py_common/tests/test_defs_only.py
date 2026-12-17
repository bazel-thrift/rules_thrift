import unittest

import acme.defs_only.ttypes as defs_only_ttypes
from acme.defs_only.constants import API_VERSION


class DefsOnlyThriftTest(unittest.TestCase):
    def test_typedef_and_const_only_schema_generates_py_modules(self):
        self.assertEqual(API_VERSION, "v1")
        self.assertIsNotNone(defs_only_ttypes)


if __name__ == "__main__":
    unittest.main()
