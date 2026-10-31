#include "assembly.h"

// __mulsi3: 32-bit multiply for IA-16 (i16 pairs)
// Arguments: on stack per CC_IA16 (all args in 2-byte stack slots)
//   [BP+4] = a_lo, [BP+6] = a_hi, [BP+8] = b_lo, [BP+10] = b_hi
// Result: DX:AX = a * b (low 32 bits)
    .code16
    IA16_TEXT(__mulsi3)
    .globl __mulsi3
__mulsi3:
    pushw   %bp
    movw    %sp, %bp
    pushw   %si
    pushw   %bx             // BX is callee-saved in the IA-16 C ABI

    movw    IA16_ARG(4)(%bp), %ax     // a_lo
    movw    IA16_ARG(6)(%bp), %si     // a_hi
    movw    IA16_ARG(8)(%bp), %cx     // b_lo

    // result_lo = a_lo * b_lo (using 16-bit MUL: DX:AX = AX * operand)
    mulw    %cx             // DX:AX = a_lo * b_lo
    movw    %dx, %bx        // bx = hi(a_lo * b_lo)

    // result_hi += a_hi * b_lo
    xchgw   %si, %ax        // ax = a_hi, si = lo(a_lo * b_lo)
    mulw    %cx             // ax = lo(a_hi * b_lo)
    addw    %ax, %bx

    // result_hi += a_lo * b_hi
    movw    IA16_ARG(4)(%bp), %ax     // a_lo
    mulw    IA16_ARG(10)(%bp)          // ax = lo(a_lo * b_hi)
    addw    %ax, %bx

    movw    %si, %ax         // result_lo
    movw    %bx, %dx         // result_hi

    popw    %bx
    popw    %si
    popw    %bp
    IA16_RET
