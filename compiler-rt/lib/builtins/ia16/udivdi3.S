#include "assembly.h"

// __udivdi3: 64-bit unsigned divide for IA-16
// Arguments: [BP+4..BP+11] = dividend, [BP+12..BP+19] = divisor
// Result: BX:CX:DX:AX = dividend / divisor
//
// Algorithm: binary long division (shift-and-subtract), 64 iterations.
// Uses stack-local storage for quotient and remainder (4 words each).  The
// implementation needs no SI/DI temporaries, so those callee-saved registers
// remain untouched rather than sharing slots with BP-relative locals.
//
// Stack frame layout (after prologue):
//   BP-8 .. BP-1  = remainder (4 words, little-endian)
//   BP-16 .. BP-9 = quotient (4 words, little-endian)
//   BP-18         = loop counter
    .code16
    IA16_TEXT(__udivdi3)
    .globl __udivdi3
__udivdi3:
    pushw   %bp
    movw    %sp, %bp
    subw    $18, %sp        // 8 remainder + 8 quotient + 2 counter

    // Zero out remainder and quotient
    xorw    %ax, %ax
    movw    %ax, -2(%bp)    // remainder word 3 (MSW)
    movw    %ax, -4(%bp)    // remainder word 2
    movw    %ax, -6(%bp)    // remainder word 1
    movw    %ax, -8(%bp)    // remainder word 0 (LSW)
    movw    %ax, -10(%bp)   // quotient word 3
    movw    %ax, -12(%bp)   // quotient word 2
    movw    %ax, -14(%bp)   // quotient word 1
    movw    %ax, -16(%bp)   // quotient word 0

    // Check for division by zero
    movw    IA16_ARG(12)(%bp), %ax
    orw     IA16_ARG(14)(%bp), %ax
    orw     IA16_ARG(16)(%bp), %ax
    orw     IA16_ARG(18)(%bp), %ax
    jz      .Ludiv_done     // divisor == 0, return 0

    movw    $64, -18(%bp)   // loop counter: 64 iterations

.Ludiv_loop:
    // remainder = remainder << 1
    shlw    $1, -8(%bp)
    rclw    $1, -6(%bp)
    rclw    $1, -4(%bp)
    rclw    $1, -2(%bp)

    // remainder |= (dividend >> 63) & 1
    // We extract the MSB of dividend by testing bit 15 of word 3
    testw   $0x8000, IA16_ARG(10)(%bp)
    jz      .Ludiv_no_bit
    orw     $1, -8(%bp)
.Ludiv_no_bit:

    // dividend = dividend << 1
    shlw    $1, IA16_ARG(4)(%bp)
    rclw    $1, IA16_ARG(6)(%bp)
    rclw    $1, IA16_ARG(8)(%bp)
    rclw    $1, IA16_ARG(10)(%bp)

    // quotient = quotient << 1
    shlw    $1, -16(%bp)
    rclw    $1, -14(%bp)
    rclw    $1, -12(%bp)
    rclw    $1, -10(%bp)

    // Compare remainder >= divisor (unsigned 64-bit compare)
    // Compare from MSW to LSW
    movw    -2(%bp), %ax    // remainder word 3
    cmpw    IA16_ARG(18)(%bp), %ax    // vs divisor word 3
    ja      .Ludiv_sub
    jb      .Ludiv_next
    movw    -4(%bp), %ax    // remainder word 2
    cmpw    IA16_ARG(16)(%bp), %ax    // vs divisor word 2
    ja      .Ludiv_sub
    jb      .Ludiv_next
    movw    -6(%bp), %ax    // remainder word 1
    cmpw    IA16_ARG(14)(%bp), %ax    // vs divisor word 1
    ja      .Ludiv_sub
    jb      .Ludiv_next
    movw    -8(%bp), %ax    // remainder word 0
    cmpw    IA16_ARG(12)(%bp), %ax    // vs divisor word 0
    jb      .Ludiv_next

.Ludiv_sub:
    // remainder -= divisor
    movw    IA16_ARG(12)(%bp), %ax
    subw    %ax, -8(%bp)
    movw    IA16_ARG(14)(%bp), %ax
    sbbw    %ax, -6(%bp)
    movw    IA16_ARG(16)(%bp), %ax
    sbbw    %ax, -4(%bp)
    movw    IA16_ARG(18)(%bp), %ax
    sbbw    %ax, -2(%bp)

    // quotient |= 1
    orw     $1, -16(%bp)

.Ludiv_next:
    decw    -18(%bp)
    jnz     .Ludiv_loop

.Ludiv_done:
    // Load quotient into BX:CX:DX:AX
    movw    -16(%bp), %ax   // quotient word 0 (LSW)
    movw    -14(%bp), %dx   // quotient word 1
    movw    -12(%bp), %cx   // quotient word 2
    movw    -10(%bp), %bx   // quotient word 3 (MSW)

    movw    %bp, %sp
    popw    %bp
    IA16_RET
