include "idl/common.thrift"
include "length.thrift"

namespace java e2e.shapes

struct Circle {
  1: length.Length radius,
  2: common.Stroke stroke,
}

struct Drawing {
  1: list<Circle> circles,
}
