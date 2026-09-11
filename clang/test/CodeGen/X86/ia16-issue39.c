// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small \
// RUN:   -std=gnu23 -Oz -ffreestanding -fno-builtin -emit-obj -o %t.o %s

#include <stdbool.h>

// Keep this reducer focused on byte comparisons that are widened for 8086.
// The size-optimized lowering turns the signed sign-bit checks into COND_S and
// COND_NS conditions before EmitCmp widens the byte operands.
bool validate(const char *args) {
  unsigned len = 0;
  while (args[len]) {
    if (len >= 126 || (unsigned char)args[len] >= 128)
      return false;
    ++len;
  }
  return true;
}
