// __ashlsi3: 32-bit left shift for IA-16
// Arguments: [BP+4]=val_lo, [BP+6]=val_hi, [BP+8]=shift_count
// Result: DX:AX = val << count
    .code16
    .text
    .globl __ashlsi3
__ashlsi3:
    pushw   %bp
    movw    %sp, %bp
    movw    4(%bp), %ax     // val_lo
    movw    6(%bp), %dx     // val_hi
    movw    8(%bp), %cx     // shift count
    andw    $31, %cx
    jz      .Ldone_shl
.Lloop_shl:
    shlw    $1, %ax
    rclw    $1, %dx
    decw    %cx
    jnz     .Lloop_shl
.Ldone_shl:
    popw    %bp
    retw
