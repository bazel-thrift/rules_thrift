#include <string>

#include <gtest/gtest.h>
#include <thrift/lib/cpp2/protocol/Serializer.h>

#include "gen-cpp2/brush_types.h"

TEST(Brush, IncludesALibraryOfAnotherPackageByItsBareFileName) {
  e2e::paint::Brush brush;
  brush.swatch()->name() = "teal";
  brush.width() = 4;

  const auto bytes = apache::thrift::CompactSerializer::serialize<std::string>(brush);

  EXPECT_EQ(apache::thrift::CompactSerializer::deserialize<e2e::paint::Brush>(bytes), brush);
}
