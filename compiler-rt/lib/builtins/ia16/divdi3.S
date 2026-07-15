// __divdi3: 64-bit signed divide for IA-16
// Handles sign, then calls __udivdi3.
// Arguments: [BP+4..BP+11] = dividend, [BP+12..BP+19] = divisor
// Result: BX:CX:DX:AX = dividend / divisor (signed)
    .code16
    .text
    .globl __divdi3
__divdi3:
    pushw   %bp
    movw    %sp, %bp

    // Determine result sign: XOR of input signs (MSW bit 15)
    movw    10(%bp), %ax    // dividend word 3 (sign)
    xorw    18(%bp), %ax    // XOR with divisor word 3 (sign)
    pushw   %ax             // save sign on stack [BP-2]

    // Negate dividend if negative
    testw   $0x8000, 10(%bp)
    jz      .Ldiv64_pos_a
    negw    4(%bp)
    adcw    $0, 6(%bp)
    negw    6(%bp)
    adcw    $0, 8(%bp)
    negw    8(%bp)
    adcw    $0, 10(%bp)
    negw    10(%bp)
.Ldiv64_pos_a:

    // Negate divisor if negative
    testw   $0x8000, 18(%bp)
    jz      .Ldiv64_pos_b
    negw    12(%bp)
    adcw    $0, 14(%bp)
    negw    14(%bp)
    adcw    $0, 16(%bp)
    negw    16(%bp)
    adcw    $0, 18(%bp)
    negw    18(%bp)
.Ldiv64_pos_b:

    // Call unsigned divide
    pushw   18(%bp)
    pushw   16(%bp)
    pushw   14(%bp)
    pushw   12(%bp)
    pushw   10(%bp)
    pushw   8(%bp)
    pushw   6(%bp)
    pushw   4(%bp)
    callw   __udivdi3
    addw    $16, %sp

    // Negate result if signs differed.
    // Return value is in BX:CX:DX:AX — all GPRs occupied.
    // The saved sign is at [BP-2]. We still have BP valid.
    testw   $0x8000, -2(%bp)
    jz      .Ldiv64_done
    negw    %ax
    adcw    $0, %dx
    negw    %dx
    adcw    $0, %cx
    negw    %cx
    adcw    $0, %bx
    negw    %bx

.Ldiv64_done:
    movw    %bp, %sp        // clean up stack (drop saved sign)
    popw    %bp
    retw
