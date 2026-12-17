import unittest

import acme
from acme.alpha.ttypes import Order
from acme.common.ttypes import Metadata, Status
from acme.ttypes import RootInfo
from thrift import TSerialization
from thrift.protocol import TBinaryProtocol


class ParentChildNamespaceAllInitTest(unittest.TestCase):
    def test_parent_and_child_namespaces_compose_with_init_file_policy_all(self):
        self.assertIsNone(acme.__file__)
        root = RootInfo(cluster="prod-1", shard=3)
        order = Order(meta=Metadata(id=1, region="us"), status=Status.PENDING, tags=[])
        self.assertEqual(root.cluster, "prod-1")
        self.assertEqual(order.meta.id, 1)

        factory = TBinaryProtocol.TBinaryProtocolFactory()
        decoded = RootInfo()
        TSerialization.deserialize(
            decoded,
            TSerialization.serialize(root, protocol_factory=factory),
            protocol_factory=factory,
        )
        self.assertEqual(decoded, root)


if __name__ == "__main__":
    unittest.main()
