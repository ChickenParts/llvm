#include "assembly.h"

// __ashrsi3: 32-bit arithmetic right shift for IA-16
// Arguments: [BP+4]=val_lo, [BP+6]=val_hi, [BP+8]=shift_count
// Result: DX:AX = val >> count (arithmetic)
    .code16
    IA16_TEXT(__ashrsi3)
    .globl __ashrsi3
__ashrsi3:
    pushw   %bp
    movw    %sp, %bp
    movw    IA16_ARG(4)(%bp), %ax
    movw    IA16_ARG(6)(%bp), %dx
    movw    IA16_ARG(8)(%bp), %cx
    andw    $31, %cx
    jz      .Ldone_sar
.Lloop_sar:
    sarw    $1, %dx
    rcrw    $1, %ax
    decw    %cx
    jnz     .Lloop_sar
.Ldone_sar:
    popw    %bp
    IA16_RET
