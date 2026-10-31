#include "assembly.h"

// __modsi3: 32-bit signed modulo for IA-16
// Result has same sign as dividend.
    .code16
    IA16_TEXT(__modsi3)
    .globl __modsi3
__modsi3:
    pushw   %bp
    movw    %sp, %bp

    // Save dividend sign
    pushw   IA16_ARG(6)(%bp)          // dividend_hi (sign bit)

    // Make both positive
    testw   $0x8000, IA16_ARG(6)(%bp)
    jz      .Lmod_pos_a
    negw    IA16_ARG(4)(%bp)
    adcw    $0, IA16_ARG(6)(%bp)
    negw    IA16_ARG(6)(%bp)
.Lmod_pos_a:
    testw   $0x8000, IA16_ARG(10)(%bp)
    jz      .Lmod_pos_b
    negw    IA16_ARG(8)(%bp)
    adcw    $0, IA16_ARG(10)(%bp)
    negw    IA16_ARG(10)(%bp)
.Lmod_pos_b:

    // Unsigned modulo
    pushw   IA16_ARG(10)(%bp)
    pushw   IA16_ARG(8)(%bp)
    pushw   IA16_ARG(6)(%bp)
    pushw   IA16_ARG(4)(%bp)
    IA16_CALL(__umodsi3)
    addw    $8, %sp

    // Negate if dividend was negative
    popw    %cx
    testw   $0x8000, %cx
    jz      .Lmod_done
    negw    %ax
    adcw    $0, %dx
    negw    %dx

.Lmod_done:
    popw    %bp
    IA16_RET
