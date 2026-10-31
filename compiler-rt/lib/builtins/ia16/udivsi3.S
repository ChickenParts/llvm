#include "assembly.h"

// __udivsi3: 32-bit unsigned divide for IA-16
// Arguments: [BP+4]=dividend_lo, [BP+6]=dividend_hi,
//            [BP+8]=divisor_lo,  [BP+10]=divisor_hi
// Result: DX:AX = dividend / divisor
//
// Restoring binary long division. Runtime is bounded at 32 iterations for every
// non-zero divisor; unlike repeated subtraction this cannot take billions of
// iterations for values such as UINT32_MAX / 1.
    .code16
    IA16_TEXT(__udivsi3)
    .globl __udivsi3
__udivsi3:
    pushw   %bp
    movw    %sp, %bp
    subw    $12, %sp

    // Locals (little-endian words):
    //   [BP-12:BP-10] shifting dividend
    //   [BP-8 :BP-6 ] quotient
    //   [BP-4 :BP-2 ] remainder
    movw    IA16_ARG(4)(%bp), %ax
    movw    %ax, -12(%bp)
    movw    IA16_ARG(6)(%bp), %ax
    movw    %ax, -10(%bp)
    xorw    %ax, %ax
    movw    %ax, -8(%bp)
    movw    %ax, -6(%bp)
    movw    %ax, -4(%bp)
    movw    %ax, -2(%bp)

    // Division by zero is undefined in C; return zero deterministically.
    movw    IA16_ARG(8)(%bp), %ax
    orw     IA16_ARG(10)(%bp), %ax
    jz      .Ludiv32_done

    movw    $32, %cx
.Ludiv32_loop:
    // remainder = (remainder << 1) | dividend_msb
    shlw    $1, -4(%bp)
    rclw    $1, -2(%bp)
    testw   $0x8000, -10(%bp)
    jz      .Ludiv32_no_bit
    orw     $1, -4(%bp)
.Ludiv32_no_bit:

    // Consume the next dividend bit and make room in the quotient.
    shlw    $1, -12(%bp)
    rclw    $1, -10(%bp)
    shlw    $1, -8(%bp)
    rclw    $1, -6(%bp)

    // if (remainder >= divisor) { remainder -= divisor; quotient |= 1; }
    movw    -2(%bp), %ax
    cmpw    IA16_ARG(10)(%bp), %ax
    ja      .Ludiv32_sub
    jb      .Ludiv32_next
    movw    -4(%bp), %ax
    cmpw    IA16_ARG(8)(%bp), %ax
    jb      .Ludiv32_next
.Ludiv32_sub:
    movw    IA16_ARG(8)(%bp), %ax
    subw    %ax, -4(%bp)
    movw    IA16_ARG(10)(%bp), %ax
    sbbw    %ax, -2(%bp)
    orw     $1, -8(%bp)

.Ludiv32_next:
    decw    %cx
    jnz     .Ludiv32_loop

.Ludiv32_done:
    movw    -8(%bp), %ax
    movw    -6(%bp), %dx
    movw    %bp, %sp
    popw    %bp
    IA16_RET
