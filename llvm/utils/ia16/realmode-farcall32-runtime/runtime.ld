/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
OUTPUT_FORMAT(binary)
ENTRY(_start)
SECTIONS {
  . = 0x100;
  .text : {
    *(.start) *(.text*)
    . = ALIGN(16);
    *(.fartext .fartext.*)
  }
  .data : { *(.rodata*) *(.data*) }
  .bss : { *(.bss*) *(COMMON) }
  .debug_stack (NOLOAD) : {
    . = ALIGN(16);
    __debug_stack_bottom = .;
    . += 1024;
    __debug_stack_top = .;
    __debug_stack_scratch = .;
    . += 12;
  }
  ASSERT(_start == 0x100, "COM entry moved")
  ASSERT(. < 0xf000, "COM payload overlaps monitor stack")
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
