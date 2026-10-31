#include "assembly.h"

// __divdi3: 64-bit signed divide for IA-16
// Handles sign, then calls __udivdi3.
// Arguments: [BP+4..BP+11] = dividend, [BP+12..BP+19] = divisor
// Result: BX:CX:DX:AX = dividend / divisor (signed)
    .code16
    IA16_TEXT(__divdi3)
    .globl __divdi3
__divdi3:
    pushw   %bp
    movw    %sp, %bp

    // Determine result sign: XOR of input signs (MSW bit 15)
    movw    IA16_ARG(10)(%bp), %ax    // dividend word 3 (sign)
    xorw    IA16_ARG(18)(%bp), %ax    // XOR with divisor word 3 (sign)
    pushw   %ax             // save sign on stack [BP-2]

    // Negate the dividend if negative.  Complement every word and then add
    // one from the least-significant word so carry propagates correctly across
    // any run of 0xffff limbs.
    testw   $0x8000, IA16_ARG(10)(%bp)
    jz      .Ldiv64_pos_a
    notw    IA16_ARG(4)(%bp)
    notw    IA16_ARG(6)(%bp)
    notw    IA16_ARG(8)(%bp)
    notw    IA16_ARG(10)(%bp)
    addw    $1, IA16_ARG(4)(%bp)
    adcw    $0, IA16_ARG(6)(%bp)
    adcw    $0, IA16_ARG(8)(%bp)
    adcw    $0, IA16_ARG(10)(%bp)
.Ldiv64_pos_a:

    // Negate the divisor if negative using the same full-width carry chain.
    testw   $0x8000, IA16_ARG(18)(%bp)
    jz      .Ldiv64_pos_b
    notw    IA16_ARG(12)(%bp)
    notw    IA16_ARG(14)(%bp)
    notw    IA16_ARG(16)(%bp)
    notw    IA16_ARG(18)(%bp)
    addw    $1, IA16_ARG(12)(%bp)
    adcw    $0, IA16_ARG(14)(%bp)
    adcw    $0, IA16_ARG(16)(%bp)
    adcw    $0, IA16_ARG(18)(%bp)
.Ldiv64_pos_b:

    // Call unsigned divide
    pushw   IA16_ARG(18)(%bp)
    pushw   IA16_ARG(16)(%bp)
    pushw   IA16_ARG(14)(%bp)
    pushw   IA16_ARG(12)(%bp)
    pushw   IA16_ARG(10)(%bp)
    pushw   IA16_ARG(8)(%bp)
    pushw   IA16_ARG(6)(%bp)
    pushw   IA16_ARG(4)(%bp)
    IA16_CALL(__udivdi3)
    addw    $16, %sp

    // Negate result if signs differed.  The return value occupies
    // BX:CX:DX:AX, so complement all four limbs before one ADD/ADC chain.
    testw   $0x8000, -2(%bp)
    jz      .Ldiv64_done
    notw    %ax
    notw    %dx
    notw    %cx
    notw    %bx
    addw    $1, %ax
    adcw    $0, %dx
    adcw    $0, %cx
    adcw    $0, %bx

.Ldiv64_done:
    movw    %bp, %sp        // clean up stack (drop saved sign)
    popw    %bp
    IA16_RET
