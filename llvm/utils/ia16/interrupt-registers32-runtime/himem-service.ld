/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
OUTPUT_FORMAT(elf32-i386)
ENTRY(_start)
SECTIONS {
  . = 0;
  .text : { *(.start) *(.text*) }
  .service ALIGN(16) : { KEEP(*(.service)) }
  .data : {
    e820_service_segment = .;
    SHORT(HIMEM_LOAD_SEGMENT + ADDR(.service) / 16);
    *(.data*) *(.rodata*)
  }
  .bss : { *(.bss*) *(COMMON) }
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
