/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
OUTPUT_FORMAT(elf32-i386)
ENTRY(_start)
__ia16_selector_.text = 0x1000;
__ia16_offset_origin_.text = 0;
__ia16_selector_.data = 0x1000;
__ia16_offset_origin_.data = 0;
__ia16_selector_.bss = 0x1000;
__ia16_offset_origin_.bss = 0;
SECTIONS {
  . = 0;
  .text 0 : AT(0) { *(.start) *(.text*) *(.fartext .fartext.*) }
  .data : AT(LOADADDR(.text) + SIZEOF(.text)) { *(.data*) *(.rodata*) }
  .bss : AT(LOADADDR(.data) + SIZEOF(.data)) { *(.bss*) *(COMMON) }
  ASSERT(_start == 0, "boot entry moved")
  ASSERT(. <= 8192, "boot payload overflow")
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
