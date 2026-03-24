// __udivsi3: 32-bit unsigned divide for IA-16
// Uses repeated subtraction for simplicity (correct but slow).
// A proper shift-and-subtract implementation needs more registers than
// 8086 provides — optimization is a follow-up.
//
// Arguments: [BP+4]=dividend_lo, [BP+6]=dividend_hi, [BP+8]=divisor_lo, [BP+10]=divisor_hi
// Result: DX:AX = dividend / divisor
    .code16
    .text
    .globl __udivsi3
__udivsi3:
    pushw   %bp
    movw    %sp, %bp
    pushw   %si
    pushw   %di

    movw    4(%bp), %si     // dividend_lo
    movw    6(%bp), %di     // dividend_hi
    movw    8(%bp), %bx     // divisor_lo
    movw    10(%bp), %cx    // divisor_hi
    xorw    %ax, %ax        // quotient_lo
    xorw    %dx, %dx        // quotient_hi

    // Check divisor == 0
    movw    %bx, %bp
    orw     %cx, %bp
    jz      .Ldiv_done       // divide by zero → return 0

    // Simple: repeated subtraction (correct for small quotients)
    // For large quotients this is slow but correct.
.Ldiv_loop:
    // Compare dividend >= divisor
    cmpw    %cx, %di        // hi words
    ja      .Ldiv_sub
    jb      .Ldiv_done
    cmpw    %bx, %si        // lo words
    jb      .Ldiv_done

.Ldiv_sub:
    subw    %bx, %si
    sbbw    %cx, %di
    addw    $1, %ax
    adcw    $0, %dx
    jmp     .Ldiv_loop

.Ldiv_done:
    popw    %di
    popw    %si
    popw    %bp
    retw
