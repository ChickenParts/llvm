/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
ENTRY(_start)
SECTIONS {
  . = 0x100;
  .text : { *(.text.entry) *(.text .text.*) }
  .rodata : { *(.rodata .rodata.*) }
  .data : { *(.data .data.*) }
  .bss : { *(.bss .bss.* COMMON) }
  ASSERT(_start == 0x100, "COM probe entry must be at offset 0x100")
  ASSERT(. <= 0xE000, "COM probe overlaps reserved test stack")
  /DISCARD/ : { *(.comment .note.* .llvm_addrsig) }
}
