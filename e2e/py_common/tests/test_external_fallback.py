import unittest

from acme.common.constants import DEFAULT_ENV
from acme.common.ttypes import Metadata, Status


class ExternalRepoFallbackTest(unittest.TestCase):
    def test_external_thrift_library_direct_copy_fallback(self):
        self.assertEqual(DEFAULT_ENV, "prod")
        meta = Metadata(id=123, region="eu-central")
        self.assertEqual(meta.id, 123)
        self.assertEqual(Status.PENDING, 1)


if __name__ == "__main__":
    unittest.main()
