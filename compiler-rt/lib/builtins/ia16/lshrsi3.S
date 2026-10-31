#include "assembly.h"

// __lshrsi3: 32-bit logical right shift for IA-16
// Arguments: [BP+4]=val_lo, [BP+6]=val_hi, [BP+8]=shift_count
// Result: DX:AX = val >> count (logical)
    .code16
    IA16_TEXT(__lshrsi3)
    .globl __lshrsi3
__lshrsi3:
    pushw   %bp
    movw    %sp, %bp
    movw    IA16_ARG(4)(%bp), %ax
    movw    IA16_ARG(6)(%bp), %dx
    movw    IA16_ARG(8)(%bp), %cx
    andw    $31, %cx
    jz      .Ldone_shr
.Lloop_shr:
    shrw    $1, %dx
    rcrw    $1, %ax
    decw    %cx
    jnz     .Lloop_shr
.Ldone_shr:
    popw    %bp
    IA16_RET
