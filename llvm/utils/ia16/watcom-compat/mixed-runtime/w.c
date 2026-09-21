// Open Watcom half of the mixed-toolchain real-mode fixture.
#include "shared.h"

unsigned short w_bx(unsigned short a) { return a + 7; }
unsigned short w_pair(unsigned short a, unsigned short b) { return a - b; }
unsigned short w_dx(void) { return 1234; }
unsigned short w_caller(unsigned short a, unsigned short b) { return a + 3 * b; }
unsigned short w_routine(unsigned short a, unsigned short b) { return a + 5 * b; }

unsigned short w_driver(void) {
  return (l_bx(35) != 42) | ((l_pair(100, 31) != 69) << 1) |
         ((l_dx() != 1234) << 2) | ((l_caller(7, 11) != 40) << 3) |
         ((l_routine(7, 11) != 62) << 4);
}

void w_si(void) { __asm { mov si,0 } }
