/* Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
OUTPUT_FORMAT(elf32-i386)
ENTRY(_start)
SECTIONS {
  . = 0;
  .text : { *(.text*) }
  .data : { *(.data*) *(.rodata*) }
  .bss : { *(.bss*) *(COMMON) }
  ASSERT(_start == 0, "boot entry moved")
  ASSERT(. <= 8192, "boot payload overflow")
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
