#include "assembly.h"

// __divsi3: 32-bit signed divide for IA-16
// Handles sign, then calls __udivsi3.
// Arguments: [BP+4]=dividend_lo, [BP+6]=dividend_hi, [BP+8]=divisor_lo, [BP+10]=divisor_hi
// Result: DX:AX = dividend / divisor (signed)
    .code16
    IA16_TEXT(__divsi3)
    .globl __divsi3
__divsi3:
    pushw   %bp
    movw    %sp, %bp

    // Determine result sign: XOR of input signs
    movw    IA16_ARG(6)(%bp), %ax     // dividend_hi
    xorw    IA16_ARG(10)(%bp), %ax    // XOR with divisor_hi
    pushw   %ax             // save sign on stack

    // Negate dividend if negative
    testw   $0x8000, IA16_ARG(6)(%bp)
    jz      .Ldiv_pos_a
    negw    IA16_ARG(4)(%bp)
    adcw    $0, IA16_ARG(6)(%bp)
    negw    IA16_ARG(6)(%bp)
.Ldiv_pos_a:

    // Negate divisor if negative
    testw   $0x8000, IA16_ARG(10)(%bp)
    jz      .Ldiv_pos_b
    negw    IA16_ARG(8)(%bp)
    adcw    $0, IA16_ARG(10)(%bp)
    negw    IA16_ARG(10)(%bp)
.Ldiv_pos_b:

    // Call unsigned divide
    pushw   IA16_ARG(10)(%bp)
    pushw   IA16_ARG(8)(%bp)
    pushw   IA16_ARG(6)(%bp)
    pushw   IA16_ARG(4)(%bp)
    IA16_CALL(__udivsi3)
    addw    $8, %sp

    // Negate result if signs differed
    popw    %cx             // saved sign
    testw   $0x8000, %cx
    jz      .Ldiv_done
    negw    %ax
    adcw    $0, %dx
    negw    %dx

.Ldiv_done:
    popw    %bp
    IA16_RET
