#include "assembly.h"

// __umoddi3: 64-bit unsigned modulo for IA-16
// Arguments: [BP+4..BP+11] = dividend, [BP+12..BP+19] = divisor
// Result: BX:CX:DX:AX = dividend % divisor
//
// Algorithm: identical to __udivdi3 but returns the remainder instead.  No
// SI/DI temporaries are required, so BP-relative locals begin immediately
// below the saved frame pointer without overlapping callee-saved registers.
//
// Stack frame layout (after prologue):
//   BP-8 .. BP-1  = remainder (4 words, little-endian)
//   BP-10         = loop counter
    .code16
    IA16_TEXT(__umoddi3)
    .globl __umoddi3
__umoddi3:
    pushw   %bp
    movw    %sp, %bp
    subw    $10, %sp        // 8 remainder + 2 counter

    // Zero out remainder
    xorw    %ax, %ax
    movw    %ax, -2(%bp)    // remainder word 3 (MSW)
    movw    %ax, -4(%bp)    // remainder word 2
    movw    %ax, -6(%bp)    // remainder word 1
    movw    %ax, -8(%bp)    // remainder word 0 (LSW)

    // Check for division by zero
    movw    IA16_ARG(12)(%bp), %ax
    orw     IA16_ARG(14)(%bp), %ax
    orw     IA16_ARG(16)(%bp), %ax
    orw     IA16_ARG(18)(%bp), %ax
    jz      .Lumod_done     // divisor == 0, return 0

    movw    $64, -10(%bp)   // loop counter

.Lumod_loop:
    // remainder = remainder << 1
    shlw    $1, -8(%bp)
    rclw    $1, -6(%bp)
    rclw    $1, -4(%bp)
    rclw    $1, -2(%bp)

    // remainder |= (dividend >> 63) & 1
    testw   $0x8000, IA16_ARG(10)(%bp)
    jz      .Lumod_no_bit
    orw     $1, -8(%bp)
.Lumod_no_bit:

    // dividend = dividend << 1
    shlw    $1, IA16_ARG(4)(%bp)
    rclw    $1, IA16_ARG(6)(%bp)
    rclw    $1, IA16_ARG(8)(%bp)
    rclw    $1, IA16_ARG(10)(%bp)

    // Compare remainder >= divisor
    movw    -2(%bp), %ax
    cmpw    IA16_ARG(18)(%bp), %ax
    ja      .Lumod_sub
    jb      .Lumod_next
    movw    -4(%bp), %ax
    cmpw    IA16_ARG(16)(%bp), %ax
    ja      .Lumod_sub
    jb      .Lumod_next
    movw    -6(%bp), %ax
    cmpw    IA16_ARG(14)(%bp), %ax
    ja      .Lumod_sub
    jb      .Lumod_next
    movw    -8(%bp), %ax
    cmpw    IA16_ARG(12)(%bp), %ax
    jb      .Lumod_next

.Lumod_sub:
    // remainder -= divisor
    movw    IA16_ARG(12)(%bp), %ax
    subw    %ax, -8(%bp)
    movw    IA16_ARG(14)(%bp), %ax
    sbbw    %ax, -6(%bp)
    movw    IA16_ARG(16)(%bp), %ax
    sbbw    %ax, -4(%bp)
    movw    IA16_ARG(18)(%bp), %ax
    sbbw    %ax, -2(%bp)

.Lumod_next:
    decw    -10(%bp)
    jnz     .Lumod_loop

.Lumod_done:
    // Load remainder into BX:CX:DX:AX
    movw    -8(%bp), %ax    // remainder word 0 (LSW)
    movw    -6(%bp), %dx    // remainder word 1
    movw    -4(%bp), %cx    // remainder word 2
    movw    -2(%bp), %bx    // remainder word 3 (MSW)

    movw    %bp, %sp
    popw    %bp
    IA16_RET
