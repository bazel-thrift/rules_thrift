namespace cpp2 e2e.paint

include "palette.thrift"

struct Brush {
  1: palette.Swatch swatch;
  2: i32 width;
}
