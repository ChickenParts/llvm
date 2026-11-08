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
  . = 0x8000;
  ".bss!" : { *(".bss!") *(".bss.resident!") } :data
  ".bss&" : { *(".bss&") *(".bss.resident&") } :data
  .bss : { __bss_start = .; *(.bss) *(.bss.resident) *(COMMON) __bss_end = .; } :data
  resident_far_segment = DEFINED("resident!") ? ("resident!" >> 4) : 0x2000;
  resident_far_offset = DEFINED("resident!") ? (resident - "resident!") : resident;
  "__resident_segment!" = 0x20000;
  __bss_size = __bss_end - __bss_start;
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
