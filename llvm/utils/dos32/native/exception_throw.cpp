// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <string>

namespace {
struct Guard {
  int &destroyed;
  ~Guard() { ++destroyed; }
};
} // namespace

void throwString(int &destroyed) {
  Guard guard{destroyed};
  throw std::string("cross-object exception");
}
