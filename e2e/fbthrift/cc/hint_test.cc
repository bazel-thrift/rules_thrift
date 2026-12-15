#include <gtest/gtest.h>

#include "units/gen-cpp2/distance_types.h"

TEST(Hint, BringsTheHeaderThatCppIncludeNames) {
  e2e::units::Distance distance;
  distance.centimeters() = 3 * e2e::units::kCentimetersPerMeter;

  EXPECT_EQ(*distance.centimeters(), 300);
}
