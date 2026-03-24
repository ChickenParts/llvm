// __lshrsi3: 32-bit logical right shift for IA-16
// Arguments: [BP+4]=val_lo, [BP+6]=val_hi, [BP+8]=shift_count
// Result: DX:AX = val >> count (logical)
    .code16
    .text
    .globl __lshrsi3
__lshrsi3:
    pushw   %bp
    movw    %sp, %bp
    movw    4(%bp), %ax
    movw    6(%bp), %dx
    movw    8(%bp), %cx
    andw    $31, %cx
    jz      .Ldone_shr
.Lloop_shr:
    shrw    $1, %dx
    rcrw    $1, %ax
    decw    %cx
    jnz     .Lloop_shr
.Ldone_shr:
    popw    %bp
    retw
