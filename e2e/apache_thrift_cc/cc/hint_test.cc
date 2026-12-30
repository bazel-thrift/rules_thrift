#include <memory>

#include <gtest/gtest.h>
#include <thrift/protocol/TCompactProtocol.h>
#include <thrift/transport/TBufferTransports.h>

#include "units/gen-cpp/distance_types.h"

TEST(Hint, BringsTheHeaderThatCppIncludeNames) {
  e2e::units::Distance distance;
  distance.__set_centimeters(3 * e2e::units::kCentimetersPerMeter);

  auto buffer = std::make_shared<apache::thrift::transport::TMemoryBuffer>();
  apache::thrift::protocol::TCompactProtocol protocol(buffer);
  distance.write(&protocol);

  e2e::units::Distance decoded;
  decoded.read(&protocol);
  EXPECT_EQ(decoded.centimeters, 300);
}
