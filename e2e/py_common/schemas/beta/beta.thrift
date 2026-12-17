include "common/common.thrift"

namespace py acme.beta

struct Shipment {
  1: required common.Metadata meta
  2: required common.Status status = common.Status.SHIPPED
  3: string carrier
}
