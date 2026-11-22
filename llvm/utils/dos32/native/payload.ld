/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */

ENTRY(_start)
SECTIONS {
  .text 0 : { KEEP(*(.text._start)) *(.text .text.*) }
  .rodata : { *(.rodata .rodata.*) }
  .data : { *(.data .data.*) }
  .bss : { *(.bss .bss.* COMMON) }
  ASSERT(_start == 0, "DOS32 entry point must be at payload offset zero")
  ASSERT(. <= 0xc000, "DOS32 bootstrap image overlaps its 16 KB stack")
  /DISCARD/ : { *(.comment .eh_frame .note.GNU-stack) }
}
