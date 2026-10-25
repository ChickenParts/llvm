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
  . = 0;
  .text : { *(.start) *(.text) *(.text.*) } :text
  .data : { *(.data) *(.data.*) *(.rodata) *(.rodata.*) } :data
  .bss : { __bss_start = .; *(.bss) *(.bss.*) *(COMMON) __bss_end = .; } :data
  __bss_size = __bss_end - __bss_start;
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
