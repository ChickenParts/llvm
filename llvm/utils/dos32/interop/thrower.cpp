// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

namespace {
struct Cleanup {
  int *Result;
  ~Cleanup() { *Result = 7; }
};
} // namespace

extern "C" void dos32_throw(int Value, int *Result) {
  Cleanup OnUnwind{Result};
  throw Value + 3;
}
