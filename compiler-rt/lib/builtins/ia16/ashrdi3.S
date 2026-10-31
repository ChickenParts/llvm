#include "assembly.h"

// __ashrdi3: 64-bit arithmetic right shift for IA-16
// Arguments: [BP+4..BP+11] = val (4 words, little-endian), [BP+12] = shift count
// Result: BX:CX:DX:AX = val >> count (arithmetic, sign-extending)
    .code16
    IA16_TEXT(__ashrdi3)
    .globl __ashrdi3
__ashrdi3:
    pushw   %bp
    movw    %sp, %bp
    pushw   %si

    movw    IA16_ARG(4)(%bp), %ax     // val word 0 (LSW)
    movw    IA16_ARG(6)(%bp), %dx     // val word 1
    movw    IA16_ARG(8)(%bp), %cx     // val word 2
    movw    IA16_ARG(10)(%bp), %bx    // val word 3 (MSW)
    movw    IA16_ARG(12)(%bp), %si    // shift count
    andw    $63, %si
    jz      .Ldone_sar64

.Lloop_sar64:
    sarw    $1, %bx
    rcrw    $1, %cx
    rcrw    $1, %dx
    rcrw    $1, %ax
    decw    %si
    jnz     .Lloop_sar64

.Ldone_sar64:
    popw    %si
    popw    %bp
    IA16_RET
