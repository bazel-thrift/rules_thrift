#include <memory>

#include <gtest/gtest.h>
#include <thrift/protocol/TCompactProtocol.h>
#include <thrift/transport/TBufferTransports.h>

#include "gen-cpp/brush_types.h"

TEST(Brush, IncludesALibraryOfAnotherPackageByItsBareFileName) {
  e2e::colors::Swatch swatch;
  swatch.__set_name("teal");

  e2e::paint::Brush brush;
  brush.__set_swatch(swatch);
  brush.__set_width(4);

  auto buffer = std::make_shared<apache::thrift::transport::TMemoryBuffer>();
  apache::thrift::protocol::TCompactProtocol protocol(buffer);
  brush.write(&protocol);

  e2e::paint::Brush decoded;
  decoded.read(&protocol);
  EXPECT_EQ(decoded, brush);
}
