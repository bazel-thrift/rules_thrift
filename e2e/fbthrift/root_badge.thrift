namespace cpp2 e2e.root

include "root_label.thrift"

struct Badge {
  1: root_label.Label label;
  2: i32 rank;
}
