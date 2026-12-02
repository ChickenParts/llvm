# X86 port I/O intrinsics

`<x86systemintrin.h>` provides the freestanding port I/O functions
`x86_inb`, `x86_inw`, `x86_inl`, `x86_outb`, `x86_outw`, and `x86_outl` on
32-bit and 64-bit X86 targets. The port parameter is an unsigned 16-bit value;
read functions return an unsigned 8-, 16-, or 32-bit value, and write
functions accept a value of the corresponding width.

These functions lower to the X86 `IN` and `OUT` instructions. Ports from 0
through 255 use the instruction's immediate-port encoding when possible; other
ports are transferred through `DX`. The operations remain ordered with respect
to each other and are not removable when their result is unused.

The functions do not change processor privilege or I/O-permission state. Their
use is subject to the current privilege level and the processor's I/O
permission bitmap. The historical `__builtin_ia16_inb`, `__builtin_ia16_inw`,
`__builtin_ia16_outb`, and `__builtin_ia16_outw` builtins remain supported; on
wider X86 targets they use the same instruction lowering.
