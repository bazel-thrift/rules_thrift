include "idl/common.thrift"

namespace java e2e.shapes

struct Circle {
  1: double radius,
  2: common.Color color,
  3: common.Unit unit,
}

struct Drawing {
  1: list<Circle> circles,
  2: map<string, common.Color> palette,
}
