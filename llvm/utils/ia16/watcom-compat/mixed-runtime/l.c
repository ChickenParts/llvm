// LLVM half of the mixed-toolchain real-mode fixture.
#include "shared.h"

unsigned short l_bx(unsigned short a) { return a + 7; }
unsigned short l_pair(unsigned short a, unsigned short b) { return a - b; }
unsigned short l_dx(void) { return 1234; }
unsigned short l_caller(unsigned short a, unsigned short b) { return a + 3 * b; }
unsigned short l_routine(unsigned short a, unsigned short b) { return a + 5 * b; }

unsigned short l_driver(void) {
  return (w_bx(35) != 42) | ((w_pair(100, 31) != 69) << 1) |
         ((w_dx() != 1234) << 2) | ((w_caller(7, 11) != 40) << 3) |
         ((w_routine(7, 11) != 62) << 4);
}

// A live SI value must survive a real Watcom callee that modifies SI.
unsigned short l_pressure(void) {
  register unsigned short live __asm__("si") = 0x1234;
  __asm__ volatile("" : "+r"(live));
  w_si();
  __asm__ volatile("" : "+r"(live));
  return live != 0x1234;
}
