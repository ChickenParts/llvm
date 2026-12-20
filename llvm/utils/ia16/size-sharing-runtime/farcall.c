// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>
#define CORE __attribute__((noinline, section(".text.kernel.core")))
#define WRAP(N)                                                               \
  CORE void w##N(unsigned long target, ia16_regs_t *r) {                       \
    __ia16_farcall(target, r);                                                 \
  }
WRAP(1) WRAP(2) WRAP(3)

#define PUSH(N)                                                               \
  CORE void p##N(unsigned short word, ia16_regs_t *r) {                        \
    __ia16_intcall_push(0x60, word, r);                                         \
  }
PUSH(1) PUSH(2) PUSH(3)

typedef ia16_regs_t __attribute__((address_space(2))) *ss_regs_t;
#define CHAIN(N)                                                              \
  CORE void c##N(unsigned long target, ss_regs_t r) {                          \
    ia16_intrchain(target, r);                                                 \
  }
CHAIN(1) CHAIN(2) CHAIN(3)

#define STAGED(N)                                                             \
  CORE void s##N(unsigned long target, ia16_regs_t *r) {                       \
    ia16_intrchain(target, r);                                                 \
  }
STAGED(1) STAGED(2)
