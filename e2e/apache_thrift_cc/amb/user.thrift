include "sub/shared.thrift"

namespace cpp e2e.amb

struct User {
  1: shared.LeftShared shared;
}
