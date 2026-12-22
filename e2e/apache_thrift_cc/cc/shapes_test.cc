#include <memory>

#include <gtest/gtest.h>
#include <thrift/protocol/TBinaryProtocol.h>
#include <thrift/protocol/TCompactProtocol.h>
#include <thrift/transport/TBufferTransports.h>

#include "idl/gen-cpp/shapes_types.h"

namespace {

using apache::thrift::protocol::TBinaryProtocol;
using apache::thrift::protocol::TCompactProtocol;
using apache::thrift::transport::TMemoryBuffer;

}  // namespace

TEST(Polygon, RoundTripsThroughBinaryProtocol) {
  e2e::Point p1;
  p1.__set_x(0);
  p1.__set_y(0);

  e2e::Point p2;
  p2.__set_x(10);
  p2.__set_y(0);

  e2e::Point p3;
  p3.__set_x(5);
  p3.__set_y(8);

  e2e::Polygon polygon;
  polygon.__set_name("triangle");
  polygon.__set_points({p1, p2, p3});
  polygon.__set_color(e2e::Color::GREEN);

  auto buffer = std::make_shared<TMemoryBuffer>();
  TBinaryProtocol protocol(buffer);
  polygon.write(&protocol);

  e2e::Polygon decoded;
  decoded.read(&protocol);
  EXPECT_EQ(decoded, polygon);
}

TEST(Circle, RoundTripsThroughCompactProtocol) {
  e2e::Point center;
  center.__set_x(3);
  center.__set_y(-4);

  e2e::Circle circle;
  circle.__set_center(center);
  circle.__set_radius(7);

  auto buffer = std::make_shared<TMemoryBuffer>();
  TCompactProtocol protocol(buffer);
  circle.write(&protocol);

  e2e::Circle decoded;
  decoded.read(&protocol);
  EXPECT_EQ(decoded, circle);
}

TEST(InvalidShape, RoundTripsExceptionThroughBinaryProtocol) {
  e2e::InvalidShape err;
  err.__set_reason("negative radius");

  auto buffer = std::make_shared<TMemoryBuffer>();
  TBinaryProtocol protocol(buffer);
  err.write(&protocol);

  e2e::InvalidShape decoded;
  decoded.read(&protocol);
  EXPECT_EQ(decoded, err);
}
