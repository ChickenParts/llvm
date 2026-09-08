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

    // Make the dividend positive if negative.  Complement all four limbs and
    // add one with a single carry chain; alternating NEG/ADC loses carry when
    // an intermediate limb is 0xffff.
    testw   $0x8000, 10(%bp)
    jz      .Lmod64_pos_a
    notw    4(%bp)
    notw    6(%bp)
    notw    8(%bp)
    notw    10(%bp)
    addw    $1, 4(%bp)
    adcw    $0, 6(%bp)
    adcw    $0, 8(%bp)
    adcw    $0, 10(%bp)
.Lmod64_pos_a:

    // Make the divisor positive if negative using the same carry-safe form.
    testw   $0x8000, 18(%bp)
    jz      .Lmod64_pos_b
    notw    12(%bp)
    notw    14(%bp)
    notw    16(%bp)
    notw    18(%bp)
    addw    $1, 12(%bp)
    adcw    $0, 14(%bp)
    adcw    $0, 16(%bp)
    adcw    $0, 18(%bp)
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
    retw
