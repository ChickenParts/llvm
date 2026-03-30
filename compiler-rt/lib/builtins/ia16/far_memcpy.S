// TODO: implement __far_memcpy for IA-16
// __far_memcpy(far_dst, far_src, n) -- copy n bytes between far pointers
// Uses ES: segment overrides
    .code16
    .text
    .globl __far_memcpy
__far_memcpy:
    int $3  // breakpoint trap - not yet implemented
    retw
