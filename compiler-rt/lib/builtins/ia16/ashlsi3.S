#include "assembly.h"

// __ashlsi3: 32-bit left shift for IA-16
// Arguments: [BP+4]=val_lo, [BP+6]=val_hi, [BP+8]=shift_count
// Result: DX:AX = val << count
    .code16
    IA16_TEXT(__ashlsi3)
    .globl __ashlsi3
__ashlsi3:
    pushw   %bp
    movw    %sp, %bp
    movw    IA16_ARG(4)(%bp), %ax     // val_lo
    movw    IA16_ARG(6)(%bp), %dx     // val_hi
    movw    IA16_ARG(8)(%bp), %cx     // shift count
    andw    $31, %cx
    jz      .Ldone_shl
.Lloop_shl:
    shlw    $1, %ax
    rclw    $1, %dx
    decw    %cx
    jnz     .Lloop_shl
.Ldone_shl:
    popw    %bp
    IA16_RET
