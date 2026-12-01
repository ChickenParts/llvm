/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
OUTPUT_FORMAT(binary)
ENTRY(_start)
SECTIONS {
  . = 0x100;
  .text : { *(.start) *(.text*) }
  .data : { *(.rodata*) *(.data*) }
  .bss : { *(.bss*) *(COMMON) }
  ASSERT(_start == 0x100, "finish entry moved")
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
