#include <memory>

#include <gtest/gtest.h>
#include <thrift/protocol/TBinaryProtocol.h>
#include <thrift/transport/TBufferTransports.h>

#include "gen-cpp/root_badge_types.h"

TEST(Badge, IncludesALibraryOfTheRootPackage) {
  e2e::root::Label label;
  label.__set_text("gold");

  e2e::root::Badge badge;
  badge.__set_label(label);
  badge.__set_rank(1);

  auto buffer = std::make_shared<apache::thrift::transport::TMemoryBuffer>();
  apache::thrift::protocol::TBinaryProtocol protocol(buffer);
  badge.write(&protocol);

  e2e::root::Badge decoded;
  decoded.read(&protocol);
  EXPECT_EQ(decoded, badge);
}
