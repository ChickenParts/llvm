#include "assembly.h"

// __muldi3: 64-bit multiply for IA-16
// Arguments: [BP+4..BP+11] = a (4 words), [BP+12..BP+19] = b (4 words)
// Result: BX:CX:DX:AX = a * b (low 64 bits)
//
// Strategy: treat a and b as pairs of 32-bit halves:
//   a = a_hi:a_lo, b = b_hi:b_lo  (each 32 bits)
//   result_lo  = a_lo * b_lo                    (full 64-bit product)
//   result_hi += a_lo * b_hi + a_hi * b_lo      (only low 32 bits matter)
//
// We need a helper that gives us a full 32x32->64 product for the low part,
// and 32x32->32 (low word only) for the cross terms.
// We implement the 32x32->64 multiply inline using 16-bit MUL instructions.
    .code16
    IA16_TEXT(__muldi3)
    .globl __muldi3
__muldi3:
    pushw   %bp
    movw    %sp, %bp
    pushw   %si
    pushw   %di
    subw    $8, %sp         // local storage: [BP-12..BP-5] = 64-bit result

    // First: compute a_lo * b_lo (32x32 -> 64 bit result)
    // a_lo = [BP+4]:[BP+6], b_lo = [BP+12]:[BP+14]
    // Using schoolbook 16-bit multiply:
    //   a_lo = a1:a0, b_lo = b1:b0
    //   product = a0*b0 + (a1*b0 + a0*b1)<<16 + (a1*b1)<<32

    // a0*b0
    movw    IA16_ARG(4)(%bp), %ax     // a0
    mulw    IA16_ARG(12)(%bp)          // DX:AX = a0 * b0
    movw    %ax, -12(%bp)   // result word 0
    movw    %dx, %si        // carry = hi(a0*b0)

    // a1*b0
    movw    IA16_ARG(6)(%bp), %ax     // a1
    mulw    IA16_ARG(12)(%bp)          // DX:AX = a1 * b0
    addw    %ax, %si        // accumulate into word 1
    adcw    $0, %dx
    movw    %dx, %di        // carry into word 2

    // a0*b1
    movw    IA16_ARG(4)(%bp), %ax     // a0
    mulw    IA16_ARG(14)(%bp)          // DX:AX = a0 * b1
    addw    %ax, %si        // accumulate into word 1
    adcw    %dx, %di        // carry into word 2
    movw    $0, %cx
    adcw    $0, %cx         // carry into word 3

    movw    %si, -10(%bp)   // result word 1

    // a1*b1
    movw    IA16_ARG(6)(%bp), %ax     // a1
    mulw    IA16_ARG(14)(%bp)          // DX:AX = a1 * b1
    addw    %ax, %di        // accumulate into word 2
    adcw    %dx, %cx        // accumulate into word 3

    movw    %di, -8(%bp)    // result word 2
    movw    %cx, -6(%bp)    // result word 3

    // Now add cross terms: (a_hi * b_lo + a_lo * b_hi) << 32
    // These only affect result words 2 and 3 (we only need low 32 bits of each)

    // a_hi * b_lo: a_hi=[BP+8]:[BP+10], b_lo=[BP+12]:[BP+14]
    // We only need the low 32 bits of this 32x32 product
    // low32(a_hi * b_lo) = lo(a_hi_0 * b_lo_0) + (hi(a_hi_0*b_lo_0) + lo(a_hi_1*b_lo_0) + lo(a_hi_0*b_lo_1)) << 16
    // But since we only add to words 2-3, we can use __mulsi3 style inline

    // a_hi_0 * b_lo_0
    movw    IA16_ARG(8)(%bp), %ax     // a_hi word 0
    mulw    IA16_ARG(12)(%bp)          // DX:AX = a_hi_0 * b_lo_0
    addw    %ax, -8(%bp)    // add to result word 2
    adcw    %dx, -6(%bp)    // carry to result word 3

    // a_hi_1 * b_lo_0 (only low word matters for word 3)
    movw    IA16_ARG(10)(%bp), %ax    // a_hi word 1
    mulw    IA16_ARG(12)(%bp)          // AX = lo(a_hi_1 * b_lo_0)
    addw    %ax, -6(%bp)    // add to result word 3

    // a_hi_0 * b_lo_1 (only low word matters for word 3)
    movw    IA16_ARG(8)(%bp), %ax     // a_hi word 0
    mulw    IA16_ARG(14)(%bp)          // AX = lo(a_hi_0 * b_lo_1)
    addw    %ax, -6(%bp)    // add to result word 3

    // a_lo * b_hi: a_lo=[BP+4]:[BP+6], b_hi=[BP+16]:[BP+18]
    // Same treatment — only low 32 bits, added to words 2-3

    // a_lo_0 * b_hi_0
    movw    IA16_ARG(4)(%bp), %ax     // a_lo word 0
    mulw    IA16_ARG(16)(%bp)          // DX:AX = a_lo_0 * b_hi_0
    addw    %ax, -8(%bp)    // add to result word 2
    adcw    %dx, -6(%bp)    // carry to result word 3

    // a_lo_1 * b_hi_0 (only low word matters)
    movw    IA16_ARG(6)(%bp), %ax     // a_lo word 1
    mulw    IA16_ARG(16)(%bp)          // AX = lo(a_lo_1 * b_hi_0)
    addw    %ax, -6(%bp)

    // a_lo_0 * b_hi_1 (only low word matters)
    movw    IA16_ARG(4)(%bp), %ax     // a_lo word 0
    mulw    IA16_ARG(18)(%bp)          // AX = lo(a_lo_0 * b_hi_1)
    addw    %ax, -6(%bp)

    // Load result into BX:CX:DX:AX
    movw    -12(%bp), %ax   // word 0 (LSW)
    movw    -10(%bp), %dx   // word 1
    movw    -8(%bp), %cx    // word 2
    movw    -6(%bp), %bx    // word 3 (MSW)

    addw    $8, %sp
    popw    %di
    popw    %si
    popw    %bp
    IA16_RET
