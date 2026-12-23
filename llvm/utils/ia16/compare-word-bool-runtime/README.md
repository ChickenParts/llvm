# IA16 word boolean execution qualification

Run `ruby run.rb TOOLCHAIN OUTPUT` with Ninja, NASM, and QEMU installed.
The runner builds the -Oz 8086-targeted functions through native and full-LTO
links. A headless QEMU 486 guest runs an independently written 8086 assembly
oracle for all 144 pairs of unsigned dword boundary values. It checks the four
unsigned relations, word and dword equality/inequality, and a comparison with
live operands and a stored boolean. The guest also checks the restored stack.
Each lane expects ISA debug-exit status 33, records its artifacts, and has no
execution deadline.
