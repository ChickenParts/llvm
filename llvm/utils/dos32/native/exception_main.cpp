// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <cstdio>
#include <string>

void throwString(int &destroyed);

int main() {
  int destroyed = 0;
  std::string prefix("heap-backed DOS32 ");
  try {
    throwString(destroyed);
  } catch (const std::string &value) {
    prefix += value;
    if (destroyed == 1 && prefix == "heap-backed DOS32 cross-object exception")
      return std::puts(prefix.c_str()) < 0 ? 1 : 37;
  }
  return 2;
}
