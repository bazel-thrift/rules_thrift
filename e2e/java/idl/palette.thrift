include "idl/common.thrift"

namespace java e2e.palette

struct Palette {
  1: map<string, common.Color> colors,
}
