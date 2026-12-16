import os
import sys
import unittest

import acme
import acme.alpha.OrderService as order_service
from acme.alpha.ttypes import Order
from acme.beta.ttypes import Shipment
from acme.common.constants import DEFAULT_ENV
from acme.common.ttypes import Metadata, Status
from thrift import TSerialization
from thrift.protocol import TBinaryProtocol, TCompactProtocol


class ThriftPythonE2ETest(unittest.TestCase):
    def test_transitive_include_and_strip_include_prefix(self):
        self.assertEqual(DEFAULT_ENV, "prod")
        meta = Metadata(id=42, region="us-east", note="priority")
        order = Order(meta=meta, status=Status.PENDING, tags=["fragile", "rush"])
        self.assertEqual(order.meta.id, 42)
        self.assertEqual(order.status, Status.PENDING)
        self.assertTrue(hasattr(order_service, "Client"))

    def test_diamond_graph_shared_module_and_pep420_namespace(self):
        self.assertIsNone(acme.__file__)
        meta = Metadata(id=7, region="eu-west")
        order = Order(meta=meta, status=Status.PENDING, tags=[])
        shipment = Shipment(meta=meta, status=Status.SHIPPED, carrier="fast")
        self.assertIs(type(order.meta), type(shipment.meta))
        self.assertIs(sys.modules["acme.common.ttypes"].Metadata, Metadata)
        common_ttypes_copies = [
            p for p in sys.path if os.path.isfile(os.path.join(p, "acme", "common", "ttypes.py"))
        ]
        self.assertEqual(len(common_ttypes_copies), 1, common_ttypes_copies)

    def test_binary_and_compact_round_trip(self):
        original = Order(
            meta=Metadata(id=99, region="ap-south", note="roundtrip"),
            status=Status.DELIVERED,
            tags=["a", "b"],
        )
        for factory in (
            TBinaryProtocol.TBinaryProtocolFactory(),
            TCompactProtocol.TCompactProtocolFactory(),
        ):
            payload = TSerialization.serialize(original, protocol_factory=factory)
            self.assertGreater(len(payload), 0)
            decoded = Order()
            TSerialization.deserialize(decoded, payload, protocol_factory=factory)
            self.assertEqual(decoded, original)

    def test_apache_thrift_output_shape_and_runtime_hygiene(self):
        self.assertIn("meta", Order.__init__.__annotations__)
        alpha_dir = os.path.dirname(order_service.__file__)
        entries = os.listdir(alpha_dir)
        self.assertFalse(any(name.endswith("-remote") for name in entries), entries)
        self.assertFalse(any(name.endswith(".pyi") for name in entries), entries)
        self.assertFalse(
            any(path.endswith("/pyi") or "/_py_thrift/" in path and path.endswith("/pyi") for path in sys.path),
            sys.path,
        )


if __name__ == "__main__":
    unittest.main()
