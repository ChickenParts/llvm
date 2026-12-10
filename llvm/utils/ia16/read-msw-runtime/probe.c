// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

// The bootstrap calls the same compiler-generated code in both modes.
unsigned short read_pe(void) {
  return __ia16_read_msw() & 1;
}
