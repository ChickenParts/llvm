#include "assembly.h"

// __umodsi3: 32-bit unsigned modulo for IA-16
// Arguments: [BP+4]=dividend_lo, [BP+6]=dividend_hi,
//            [BP+8]=divisor_lo,  [BP+10]=divisor_hi
// Result: DX:AX = dividend % divisor
//
// Restoring binary long division with only the remainder retained.
    .code16
    IA16_TEXT(__umodsi3)
    .globl __umodsi3
__umodsi3:
    pushw   %bp
    movw    %sp, %bp
    subw    $8, %sp

    // [BP-8:BP-6] shifting dividend; [BP-4:BP-2] remainder.
    movw    IA16_ARG(4)(%bp), %ax
    movw    %ax, -8(%bp)
    movw    IA16_ARG(6)(%bp), %ax
    movw    %ax, -6(%bp)
    xorw    %ax, %ax
    movw    %ax, -4(%bp)
    movw    %ax, -2(%bp)

    movw    IA16_ARG(8)(%bp), %ax
    orw     IA16_ARG(10)(%bp), %ax
    jz      .Lumod32_done

    movw    $32, %cx
.Lumod32_loop:
    shlw    $1, -4(%bp)
    rclw    $1, -2(%bp)
    testw   $0x8000, -6(%bp)
    jz      .Lumod32_no_bit
    orw     $1, -4(%bp)
.Lumod32_no_bit:
    shlw    $1, -8(%bp)
    rclw    $1, -6(%bp)

    movw    -2(%bp), %ax
    cmpw    IA16_ARG(10)(%bp), %ax
    ja      .Lumod32_sub
    jb      .Lumod32_next
    movw    -4(%bp), %ax
    cmpw    IA16_ARG(8)(%bp), %ax
    jb      .Lumod32_next
.Lumod32_sub:
    movw    IA16_ARG(8)(%bp), %ax
    subw    %ax, -4(%bp)
    movw    IA16_ARG(10)(%bp), %ax
    sbbw    %ax, -2(%bp)

.Lumod32_next:
    decw    %cx
    jnz     .Lumod32_loop

.Lumod32_done:
    movw    -4(%bp), %ax
    movw    -2(%bp), %dx
    movw    %bp, %sp
    popw    %bp
    IA16_RET
