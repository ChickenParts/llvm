// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

extern "C" void dos32_runtime_throw(int *CleanupSeen) {
  struct CleanupProbe {
    int *Seen;
    ~CleanupProbe() { *Seen = 1; }
  } Cleanup = {CleanupSeen};
  throw 42;
}

namespace {
struct Left {
  virtual ~Left() = default;
};
struct Right {
  virtual ~Right() = default;
};
struct Both : Left, Right {};

__attribute__((noinline)) bool check_casts(Right &R, Left &L) {
  return dynamic_cast<Left *>(&R) == &L &&
         dynamic_cast<Both *>(&R) == &static_cast<Both &>(L);
}

__attribute__((noinline)) void reject_cast(Right &R) {
  (void)dynamic_cast<Left &>(R);
}
} // namespace

extern "C" void dos32_runtime_bad_cast() {
  Both Object;
  if (!check_casts(Object, Object))
    throw 43;
  Right Other;
  reject_cast(Other);
}
