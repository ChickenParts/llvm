// __umodsi3: 32-bit unsigned modulo for IA-16
// Arguments: [BP+4]=dividend_lo, [BP+6]=dividend_hi, [BP+8]=divisor_lo, [BP+10]=divisor_hi
// Result: DX:AX = dividend % divisor
    .code16
    .text
    .globl __umodsi3
__umodsi3:
    pushw   %bp
    movw    %sp, %bp

    // Call __udivsi3 to get quotient
    pushw   10(%bp)
    pushw   8(%bp)
    pushw   6(%bp)
    pushw   4(%bp)
    callw   __udivsi3
    addw    $8, %sp
    // DX:AX = quotient

    // remainder = dividend - quotient * divisor
    // Multiply quotient * divisor
    pushw   10(%bp)         // divisor_hi
    pushw   8(%bp)          // divisor_lo
    pushw   %dx             // quotient_hi
    pushw   %ax             // quotient_lo
    callw   __mulsi3
    addw    $8, %sp
    // DX:AX = quotient * divisor

    // remainder = dividend - (quotient * divisor)
    movw    4(%bp), %cx
    subw    %ax, %cx        // remainder_lo
    movw    6(%bp), %bx
    sbbw    %dx, %bx        // remainder_hi
    movw    %cx, %ax
    movw    %bx, %dx

    popw    %bp
    retw
