// __moddi3: 64-bit signed modulo for IA-16
// Result has same sign as dividend.
// Arguments: [BP+4..BP+11] = dividend, [BP+12..BP+19] = divisor
// Result: BX:CX:DX:AX = dividend % divisor (signed)
    .code16
    .text
    .globl __moddi3
__moddi3:
    pushw   %bp
    movw    %sp, %bp

    // Save dividend sign
    pushw   10(%bp)         // dividend word 3 (sign bit) [BP-2]

    // Make dividend positive if negative
    testw   $0x8000, 10(%bp)
    jz      .Lmod64_pos_a
    negw    4(%bp)
    adcw    $0, 6(%bp)
    negw    6(%bp)
    adcw    $0, 8(%bp)
    negw    8(%bp)
    adcw    $0, 10(%bp)
    negw    10(%bp)
.Lmod64_pos_a:

    // Make divisor positive if negative
    testw   $0x8000, 18(%bp)
    jz      .Lmod64_pos_b
    negw    12(%bp)
    adcw    $0, 14(%bp)
    negw    14(%bp)
    adcw    $0, 16(%bp)
    negw    16(%bp)
    adcw    $0, 18(%bp)
    negw    18(%bp)
.Lmod64_pos_b:

    // Call unsigned modulo
    pushw   18(%bp)
    pushw   16(%bp)
    pushw   14(%bp)
    pushw   12(%bp)
    pushw   10(%bp)
    pushw   8(%bp)
    pushw   6(%bp)
    pushw   4(%bp)
    callw   __umoddi3
    addw    $16, %sp

    // Negate result if dividend was negative
    testw   $0x8000, -2(%bp)
    jz      .Lmod64_done
    negw    %ax
    adcw    $0, %dx
    negw    %dx
    adcw    $0, %cx
    negw    %cx
    adcw    $0, %bx
    negw    %bx

.Lmod64_done:
    movw    %bp, %sp        // clean up stack
    popw    %bp
    retw
