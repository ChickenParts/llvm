// TODO: implement __divdi3 for IA-16 (64-bit signed divide)
    .code16
    .text
    .globl __divdi3
__divdi3:
    int $3  // breakpoint trap - not yet implemented
    retw
