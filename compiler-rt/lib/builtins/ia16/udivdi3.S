// TODO: implement __udivdi3 for IA-16 (64-bit unsigned divide)
    .code16
    .text
    .globl __udivdi3
__udivdi3:
    int $3  // breakpoint trap - not yet implemented
    retw
