// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

__attribute__((noinline)) static int inspect(int input) {
  int local = input + 7;
  return local * 2;
}

__attribute__((noinline)) static int wrapper(int input) {
  return inspect(input);
}

int main() { return wrapper(14) == 42 ? 37 : 1; }
