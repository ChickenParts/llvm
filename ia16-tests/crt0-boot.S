// Minimal CRT0 for boot sector
// BIOS loads boot sector at 0000:7C00
    .code16
    .text
    .globl _start
_start:
    // Set up segments
    xorw %ax, %ax
    movw %ax, %ds
    movw %ax, %es
    movw %ax, %ss
    movw $0x7c00, %sp
    // Call main
    callw main
    // Halt
    cli
.Lhalt:
    hlt
    jmp .Lhalt
