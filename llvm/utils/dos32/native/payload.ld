/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */

ENTRY(_start)
SECTIONS {
  .dos32.header 0 : { KEEP(*(.dos32.header)) }
  .text : { KEEP(*(.text._start)) *(.text .text.*) }
  .rodata : { *(.rodata .rodata.*) }
  .data : { *(.data .data.*) }
  .bss : { *(.bss .bss.* COMMON) }
  _end = ALIGN(., 16);
  __llvm_libc_heap_limit = _end + 0x40000;
  __dos32_stack_top = ALIGN(__llvm_libc_heap_limit + 0x10000, 0x1000);
  ASSERT(SIZEOF(.dos32.header) == 12, "expected a DOS32 payload header")
  ASSERT(__dos32_stack_top < 0x80000000, "DOS32 image is too large")
  /DISCARD/ : { *(.comment .eh_frame .note.GNU-stack) }
}
