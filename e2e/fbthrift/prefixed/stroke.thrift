namespace cpp2 e2e.prefixed

include "tip.thrift"

struct Stroke {
  1: tip.Tip tip;
  2: i32 length;
}
