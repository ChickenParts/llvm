/* Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 */
OUTPUT_FORMAT(elf32-i386)
ENTRY(_start)
PHDRS {
  text PT_LOAD FLAGS(5);
  data PT_LOAD FLAGS(6);
}
SECTIONS {
  . = 0x100;
  .text : { *(.start) *(.text) *(.text.*) } :text
  .data : { *(.data) *(.data.*) *(.rodata) *(.rodata.*) } :data
  .bss : { *(.bss) *(.bss.*) *(COMMON) } :data
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
ASSERT(. <= 0xfd00, "COM image overlaps the private stack canaries")
