/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
OUTPUT_FORMAT(elf32-i386)
ENTRY(_start)
SECTIONS {
  . = 0;
  .text : { *(.start) *(.text*) }
  .data : { *(.data*) *(.rodata*) }
  .bss : { *(.bss*) *(COMMON) }
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
