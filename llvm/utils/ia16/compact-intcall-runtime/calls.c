// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

typedef __ia16_regs __attribute__((address_space(2))) *ss_regs_ptr;

#ifdef WIDE_FUNCTION
__attribute__((target("arch=i386,no-x87")))
#endif
void compact(unsigned short ax, unsigned short bx)
    __attribute__((address_space(5))) {
#ifdef BASELINE
  __ia16_regs r = {.ax = ax, .bx = bx};
  __ia16_intcall(0x60, &r);
#else
  __ia16_intcall_axbx(0x60, ax, bx);
#endif
}

#ifdef WIDE_FUNCTION
__attribute__((target("arch=i386,no-x87")))
#endif
unsigned long ax_flags(unsigned short ax)
    __attribute__((address_space(5))) {
  return __ia16_intcall_ax_flags(0x62, ax);
}

void discarded(void) __attribute__((address_space(5))) {
  __ia16_regs r;
  r.ax = 0x0e41;
  r.bx = 0x0207;
  r.cx = r.dx = r.si = r.di = r.bp = r.ds = r.es = r.flags = 0;
  __ia16_intcall(0x61, &r);
}

unsigned short used(void) __attribute__((address_space(5))) {
  __ia16_regs r;
  r.ax = 0x0e41;
  r.bx = 0x0207;
  r.cx = r.dx = r.si = r.di = r.bp = r.ds = r.es = r.flags = 0;
  __ia16_intcall(0x61, &r);
  return r.ax == 0x1111 && r.bx == 0x2222 && r.cx == 0x3333 &&
         r.dx == 0x4444 && r.si == 0x5555 && r.di == 0x6666 &&
         r.bp == 0x7777 && r.ds == 0x8888 && r.es == 0x9999 &&
         (r.flags & 0x0401) == 0x0401;
}

void escaped(__ia16_regs *r) __attribute__((address_space(5))) {
  __ia16_intcall(0x61, r);
}

unsigned short segment_preserved(void) __attribute__((address_space(5))) {
  __ia16_regs r;
  r.ax = 0x0e41;
  r.bx = 0x0207;
  r.cx = r.dx = r.si = r.di = r.bp = r.ds = r.es = r.flags = 0;
  /* Force a known ES value after all C frame writes, then compare both
   * segments in asm immediately after the builtin returns. */
  __asm__ volatile("movw $0x4000, %%ax\n\tmovw %%ax, %%es"
                   :
                   :
                   : "ax", "memory");
  __ia16_intcall(0x61, (ss_regs_ptr)&r);
  unsigned short preserved;
  __asm__ volatile("xorw %%ax, %%ax\n\t"
                   "movw %%ds, %%dx\n\tcmpw $0x3000, %%dx\n\tjne 1f\n\t"
                   "movw %%es, %%dx\n\tcmpw $0x4000, %%dx\n\tjne 1f\n\t"
                   "incw %%ax\n"
                   "1:"
                   : "=&a"(preserved)
                   :
                   : "dx", "cc", "memory");
  return preserved;
}
