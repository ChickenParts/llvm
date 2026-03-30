// TODO: implement __moddi3 for IA-16 (64-bit signed modulo)
    .code16
    .text
    .globl __moddi3
__moddi3:
    int $3  // breakpoint trap - not yet implemented
    retw
