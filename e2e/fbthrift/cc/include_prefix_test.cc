#include <string>

#include <gtest/gtest.h>
#include <thrift/lib/cpp2/protocol/Serializer.h>

#include "legacy/headers/gen-cpp2/stroke_types.h"
#include "legacy/headers/gen-cpp2/tip_types.h"

TEST(Stroke, IncludesALibraryUnderTheSameIncludePrefixByItsBareFileName) {
  e2e::prefixed::Stroke stroke;
  stroke.tip()->shape() = "round";
  stroke.length() = 12;

  const auto bytes = apache::thrift::CompactSerializer::serialize<std::string>(stroke);

  EXPECT_EQ(apache::thrift::CompactSerializer::deserialize<e2e::prefixed::Stroke>(bytes), stroke);
}
