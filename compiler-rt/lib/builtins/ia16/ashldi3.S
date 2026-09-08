// __ashldi3: 64-bit left shift for IA-16
// Arguments: [BP+4..BP+11] = val (4 words, little-endian), [BP+12] = shift count
// Result: BX:CX:DX:AX = val << count
    .code16
    .text
    .globl __ashldi3
__ashldi3:
    pushw   %bp
    movw    %sp, %bp
    pushw   %si

    movw    4(%bp), %ax     // val word 0 (LSW)
    movw    6(%bp), %dx     // val word 1
    movw    8(%bp), %cx     // val word 2
    movw    10(%bp), %bx    // val word 3 (MSW)
    movw    12(%bp), %si    // shift count
    andw    $63, %si
    jz      .Ldone_shl64

.Lloop_shl64:
    shlw    $1, %ax
    rclw    $1, %dx
    rclw    $1, %cx
    rclw    $1, %bx
    decw    %si
    jnz     .Lloop_shl64

.Ldone_shl64:
    popw    %si
    popw    %bp
    retw
