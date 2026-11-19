/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
OUTPUT_FORMAT(elf32-i386)
ENTRY(_start)
__ia16_selector_.text = 0x1000;
__ia16_offset_origin_.text = 0;
__ia16_selector_.data = 0x1100;
__ia16_offset_origin_.data = 0;
__ia16_selector_.bss = 0x1100;
__ia16_offset_origin_.bss = 0;
SECTIONS {
  .text 0 : AT(0) { *(.start) *(.text*) *(.fartext*) }
  .data ALIGN(16) : AT(0x1000 + ADDR(.data)) {
    *(.data*) *(.rodata*) *(.fardata*) *(.farrodata*)
  }
  .bss ALIGN(16) : AT(0x1000 + ADDR(.bss)) {
    *(.bss*) *(.farbss*) *(COMMON)
  }
  ASSERT(_start == 0, "boot entry moved")
  ASSERT(. <= 8192, "boot payload overflow")
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
