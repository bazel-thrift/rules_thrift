include "idl/ext_clash.thrift"

namespace cpp e2e.amb

struct ExternalUser {
  1: ext_clash.LocalClash clash;
}
