include "common/common.thrift"

namespace py acme.alpha

struct Order {
  1: required common.Metadata meta
  2: required common.Status status = common.Status.PENDING
  3: list<string> tags
}

service OrderService {
  Order get_order(1: common.ItemId id)
}
