include "idl/ext_clash.thrift"

namespace cpp2 e2e.amb

struct ExternalUser {
  1: ext_clash.LocalClash clash;
}
