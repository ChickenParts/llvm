// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
extern void touch(char *);
extern void corrupt(void);

__attribute__((noinline)) int protected(int x) {
  char local[16];
  touch(local);
#ifdef CORRUPT
  corrupt();
#endif
  return x;
}
