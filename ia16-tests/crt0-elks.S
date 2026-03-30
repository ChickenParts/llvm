// Minimal ELKS CRT0 for IA-16
// Entry point: calls main(), then performs ELKS exit syscall.

    .code16
    .text
    .globl _start
_start:
    callw main
    // ELKS exit syscall: AX=1 (sys_exit), BX=return code
    movw %ax, %bx
    movw $1, %ax
    int $0x80
