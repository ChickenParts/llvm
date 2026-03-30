// CRT0 for DOS MZ EXE files
// The DOS loader sets CS:IP from the MZ header, sets SS:SP from the header,
// and DS/ES point to the PSP (Program Segment Prefix).
    .code16
    .text
    .globl _start
_start:
    // DS points to PSP on entry; we need DS = CS for small model
    // (code and data in the same segment)
    movw %cs, %ax
    movw %ax, %ds
    movw %ax, %es
    // Call main
    callw main
    // Exit: INT 21h AH=4Ch, return code in AL
    movb %al, %al          // main's return value is already in AL
    movb $0x4c, %ah
    int $0x21
