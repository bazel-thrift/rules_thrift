namespace py acme.common

const string DEFAULT_ENV = "prod"

typedef i64 ItemId

enum Status {
  PENDING = 1,
  SHIPPED = 2,
  DELIVERED = 3,
}

struct Metadata {
  1: required ItemId id
  2: required string region
  3: optional string note
}
