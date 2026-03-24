// __divsi3: 32-bit signed divide for IA-16
// Handles sign, then calls __udivsi3.
// Arguments: [BP+4]=dividend_lo, [BP+6]=dividend_hi, [BP+8]=divisor_lo, [BP+10]=divisor_hi
// Result: DX:AX = dividend / divisor (signed)
    .code16
    .text
    .globl __divsi3
__divsi3:
    pushw   %bp
    movw    %sp, %bp

    // Determine result sign: XOR of input signs
    movw    6(%bp), %ax     // dividend_hi
    xorw    10(%bp), %ax    // XOR with divisor_hi
    pushw   %ax             // save sign on stack

    // Negate dividend if negative
    testw   $0x8000, 6(%bp)
    jz      .Ldiv_pos_a
    negw    4(%bp)
    adcw    $0, 6(%bp)
    negw    6(%bp)
.Ldiv_pos_a:

    // Negate divisor if negative
    testw   $0x8000, 10(%bp)
    jz      .Ldiv_pos_b
    negw    8(%bp)
    adcw    $0, 10(%bp)
    negw    10(%bp)
.Ldiv_pos_b:

    // Call unsigned divide
    pushw   10(%bp)
    pushw   8(%bp)
    pushw   6(%bp)
    pushw   4(%bp)
    callw   __udivsi3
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
    retw
