namespace cpp2 paint

include "palette.thrift"

struct Brush {
  1: palette.Swatch swatch;
}
