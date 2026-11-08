/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
OUTPUT_FORMAT(elf32-i386)
ENTRY(_start)
PHDRS { text PT_LOAD FLAGS(5); data PT_LOAD FLAGS(6); }
__ia16_selector_.text = 0x1000;
__ia16_offset_origin_.text = 0;
__ia16_selector_.data = 0x1000;
__ia16_offset_origin_.data = 0;
SECTIONS {
  . = 0;
  .text : { *(.start) *(.text) *(.text.*) } :text
  .data : { *(.data) *(.data.*) *(.rodata) *(.rodata.*) } :data
  .bss : { *(.bss) *(.bss.*) *(COMMON) } :data
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
