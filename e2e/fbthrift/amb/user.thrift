include "sub/shared.thrift"

namespace cpp2 e2e.amb

struct User {
  1: shared.LeftShared shared;
}
