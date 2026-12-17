include "ids.thrift"
include "length.thrift"

namespace java e2e.common

struct Color {
  1: i32 rgb,
}

struct Stroke {
  1: Color color,
  2: length.Length width,
  3: ids.Id id,
}
