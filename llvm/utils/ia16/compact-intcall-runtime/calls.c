// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

#ifdef WIDE_FUNCTION
__attribute__((target("arch=i386,no-x87")))
#endif
void compact(unsigned short ax, unsigned short bx) {
#ifdef BASELINE
  __ia16_regs r = {.ax = ax, .bx = bx};
  __ia16_intcall(0x60, &r);
#else
  __ia16_intcall_axbx(0x60, ax, bx);
#endif
}

void discarded(void) {
  __ia16_regs r = {.ax = 0x0e41, .bx = 0x0207};
  __ia16_intcall(0x61, &r);
}

unsigned short used(void) {
  __ia16_regs r = {.ax = 0x0e41, .bx = 0x0207};
  __ia16_intcall(0x61, &r);
  return r.ax == 0x1111 && r.bx == 0x2222 && r.cx == 0x3333 &&
         r.dx == 0x4444 && r.si == 0x5555 && r.di == 0x6666 &&
         r.bp == 0x7777 && r.ds == 0x8888 && r.es == 0x9999 &&
         (r.flags & 0x0401) == 0x0401;
}

void escaped(__ia16_regs *r) { __ia16_intcall(0x61, r); }
