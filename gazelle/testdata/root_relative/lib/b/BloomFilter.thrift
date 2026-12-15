namespace cpp2 lib.b

include "a/base.thrift"

struct BloomFilter {
  1: base.Base base;
  2: binary bits;
}
