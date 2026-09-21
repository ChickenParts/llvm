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

unsigned short w_mul(unsigned short a) { return a * a; }

// Real Watcom caller with explicit incoming-register sentinels. Keep the call
// and checks in one asm block so optimization cannot relocate either sentinel.
unsigned short w_pressure(void) {
  unsigned short result;
  __asm {
    mov bx,123
    mov dx,1234h
    mov cx,2468h
    call l_mul
    cmp ax,15129
    jne pressure_bad
    cmp dx,1234h
    jne pressure_bad
    cmp cx,2468h
    jne pressure_bad
    mov ax,3456h
    mov bx,7
    push bx
    mov bx,123
    push bx
    call l_dxmul
    cmp ax,3456h
    jne pressure_bad
    cmp dx,861
    jne pressure_bad
    xor ax,ax
    jmp pressure_done
  pressure_bad:
    mov ax,1
  pressure_done:
    mov result,ax
  }
  return result;
}

unsigned short w_dxmul(unsigned short a, unsigned short b) { return a * b; }
