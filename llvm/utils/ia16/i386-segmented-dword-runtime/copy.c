// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <stdint.h>

typedef uint32_t __attribute__((address_space(2))) *ss_u32;

// Exact naturally aligned C reproducer, compiled in a separate translation
// unit so the compiler cannot specialize it for the test arrays.
void cp_ss(ss_u32 d, ss_u32 s) {
  d[0] = s[0];
  d[1] = s[1] + d[2];
}
