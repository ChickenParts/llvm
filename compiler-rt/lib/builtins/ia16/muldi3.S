// TODO: implement __muldi3 for IA-16 (64-bit multiply)
    .code16
    .text
    .globl __muldi3
__muldi3:
    int $3  // breakpoint trap - not yet implemented
    retw
