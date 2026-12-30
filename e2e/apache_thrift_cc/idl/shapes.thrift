namespace cpp e2e

include "idl/common.thrift"

struct Polygon {
  1: string name;
  2: list<common.Point> points;
  3: common.Color color;
}

struct Circle {
  1: common.Point center;
  2: i32 radius;
}

exception InvalidShape {
  1: string reason;
}
