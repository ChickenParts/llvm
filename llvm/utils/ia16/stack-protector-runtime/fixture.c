// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
extern void touch(void);
extern void corrupt(void);

__attribute__((noinline)) int protected(int x) {
  volatile char local[16];
  local[0] = (char)x;
  touch();
#ifdef CORRUPT
  corrupt();
#endif
  return x;
}
