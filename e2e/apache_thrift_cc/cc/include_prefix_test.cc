#include <memory>

#include <gtest/gtest.h>
#include <thrift/protocol/TCompactProtocol.h>
#include <thrift/transport/TBufferTransports.h>

#include "legacy/headers/gen-cpp/stroke_types.h"
#include "legacy/headers/gen-cpp/tip_types.h"

TEST(Stroke, IncludesALibraryUnderTheSameIncludePrefixByItsBareFileName) {
  e2e::prefixed::Tip tip;
  tip.__set_shape("round");

  e2e::prefixed::Stroke stroke;
  stroke.__set_tip(tip);
  stroke.__set_length(12);

  auto buffer = std::make_shared<apache::thrift::transport::TMemoryBuffer>();
  apache::thrift::protocol::TCompactProtocol protocol(buffer);
  stroke.write(&protocol);

  e2e::prefixed::Stroke decoded;
  decoded.read(&protocol);
  EXPECT_EQ(decoded, stroke);
}
