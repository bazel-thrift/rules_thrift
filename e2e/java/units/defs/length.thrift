namespace java e2e.units

enum Unit {
  CM = 1,
  IN = 2,
}

struct Length {
  1: double value,
  2: Unit unit,
}
