// TODO: implement __umoddi3 for IA-16 (64-bit unsigned modulo)
    .code16
    .text
    .globl __umoddi3
__umoddi3:
    int $3  // breakpoint trap - not yet implemented
    retw
