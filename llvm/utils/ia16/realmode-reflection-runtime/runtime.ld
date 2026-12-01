/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
OUTPUT_FORMAT(binary)
ENTRY(_start)
SECTIONS {
  . = 0x100;
  .text : { *(.start) *(.text*) *(.fartext .fartext.*) }
  .data : { *(.rodata*) *(.data*) }
  .bss : { *(.bss*) *(COMMON) }
  ASSERT(_start == 0x100, "COM entry moved")
  ASSERT(. < 0xf000, "COM payload overlaps monitor stack")
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
