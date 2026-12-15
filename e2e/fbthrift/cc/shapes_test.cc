#include <string>

#include <gtest/gtest.h>
#include <thrift/lib/cpp2/protocol/Serializer.h>

#include "idl/gen-cpp2/shapes_types.h"

TEST(Polygon, RoundTripsThroughCompactProtocol) {
  e2e::Polygon polygon;
  polygon.name() = "triangle";
  polygon.points()->resize(3);
  polygon.color() = e2e::Color::GREEN;

  const auto bytes = apache::thrift::CompactSerializer::serialize<std::string>(polygon);

  EXPECT_EQ(apache::thrift::CompactSerializer::deserialize<e2e::Polygon>(bytes), polygon);
}

TEST(Circle, ComesFromASplitTypesFile) {
  e2e::Circle circle;
  circle.radius() = 3;

  const auto bytes = apache::thrift::BinarySerializer::serialize<std::string>(circle);

  EXPECT_EQ(apache::thrift::BinarySerializer::deserialize<e2e::Circle>(bytes).radius(), 3);
}
