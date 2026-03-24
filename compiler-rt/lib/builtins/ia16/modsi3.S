// __modsi3: 32-bit signed modulo for IA-16
// Result has same sign as dividend.
    .code16
    .text
    .globl __modsi3
__modsi3:
    pushw   %bp
    movw    %sp, %bp

    // Save dividend sign
    pushw   6(%bp)          // dividend_hi (sign bit)

    // Make both positive
    testw   $0x8000, 6(%bp)
    jz      .Lmod_pos_a
    negw    4(%bp)
    adcw    $0, 6(%bp)
    negw    6(%bp)
.Lmod_pos_a:
    testw   $0x8000, 10(%bp)
    jz      .Lmod_pos_b
    negw    8(%bp)
    adcw    $0, 10(%bp)
    negw    10(%bp)
.Lmod_pos_b:

    // Unsigned modulo
    pushw   10(%bp)
    pushw   8(%bp)
    pushw   6(%bp)
    pushw   4(%bp)
    callw   __umodsi3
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
    retw
