// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

// The DOS-hosted compiler and linker need a larger arena than ordinary
// DOS32 programs. The DPMI loader uses these reserves when sizing the image.
.weak __dos32_heap_size, __dos32_stack_size, __dos32_thread_stack_size
.set __dos32_heap_size, 0x2000000
.set __dos32_stack_size, 0x100000
.set __dos32_thread_stack_size, 0x40000

.section .note.GNU-stack,"",@progbits
