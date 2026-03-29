// Minimal CRT0 for DOS .COM files
// .COM files are loaded at CS:0100h with all segments equal
    .code16
    .text
    .globl _start
_start:
    // Stack is already set up by DOS at top of segment
    // Call main
    callw main
    // Exit via INT 21h AH=4Ch, return code in AL
    movb $0x4c, %ah
    int $0x21
