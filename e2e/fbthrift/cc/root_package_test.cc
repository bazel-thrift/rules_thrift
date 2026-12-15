#include <string>

#include <gtest/gtest.h>
#include <thrift/lib/cpp2/protocol/Serializer.h>

#include "gen-cpp2/root_badge_types.h"

TEST(Badge, IncludesALibraryOfTheRootPackage) {
  e2e::root::Badge badge;
  badge.label()->text() = "gold";
  badge.rank() = 1;

  const auto bytes = apache::thrift::CompactSerializer::serialize<std::string>(badge);

  EXPECT_EQ(apache::thrift::CompactSerializer::deserialize<e2e::root::Badge>(bytes), badge);
}
