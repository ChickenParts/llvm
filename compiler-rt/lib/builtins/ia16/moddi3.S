#include "assembly.h"

// __moddi3: 64-bit signed modulo for IA-16
// Result has same sign as dividend.
// Arguments: [BP+4..BP+11] = dividend, [BP+12..BP+19] = divisor
// Result: BX:CX:DX:AX = dividend % divisor (signed)
    .code16
    IA16_TEXT(__moddi3)
    .globl __moddi3
__moddi3:
    pushw   %bp
    movw    %sp, %bp

    // Save dividend sign
    pushw   IA16_ARG(10)(%bp)         // dividend word 3 (sign bit) [BP-2]

    // Make the dividend positive if negative.  Complement all four limbs and
    // add one with a single carry chain; alternating NEG/ADC loses carry when
    // an intermediate limb is 0xffff.
    testw   $0x8000, IA16_ARG(10)(%bp)
    jz      .Lmod64_pos_a
    notw    IA16_ARG(4)(%bp)
    notw    IA16_ARG(6)(%bp)
    notw    IA16_ARG(8)(%bp)
    notw    IA16_ARG(10)(%bp)
    addw    $1, IA16_ARG(4)(%bp)
    adcw    $0, IA16_ARG(6)(%bp)
    adcw    $0, IA16_ARG(8)(%bp)
    adcw    $0, IA16_ARG(10)(%bp)
.Lmod64_pos_a:

    // Make the divisor positive if negative using the same carry-safe form.
    testw   $0x8000, IA16_ARG(18)(%bp)
    jz      .Lmod64_pos_b
    notw    IA16_ARG(12)(%bp)
    notw    IA16_ARG(14)(%bp)
    notw    IA16_ARG(16)(%bp)
    notw    IA16_ARG(18)(%bp)
    addw    $1, IA16_ARG(12)(%bp)
    adcw    $0, IA16_ARG(14)(%bp)
    adcw    $0, IA16_ARG(16)(%bp)
    adcw    $0, IA16_ARG(18)(%bp)
.Lmod64_pos_b:

    // Call unsigned modulo
    pushw   IA16_ARG(18)(%bp)
    pushw   IA16_ARG(16)(%bp)
    pushw   IA16_ARG(14)(%bp)
    pushw   IA16_ARG(12)(%bp)
    pushw   IA16_ARG(10)(%bp)
    pushw   IA16_ARG(8)(%bp)
    pushw   IA16_ARG(6)(%bp)
    pushw   IA16_ARG(4)(%bp)
    IA16_CALL(__umoddi3)
    addw    $16, %sp

    // Negate result if dividend was negative.
    testw   $0x8000, -2(%bp)
    jz      .Lmod64_done
    notw    %ax
    notw    %dx
    notw    %cx
    notw    %bx
    addw    $1, %ax
    adcw    $0, %dx
    adcw    $0, %cx
    adcw    $0, %bx

.Lmod64_done:
    movw    %bp, %sp        // clean up stack
    popw    %bp
    IA16_RET
