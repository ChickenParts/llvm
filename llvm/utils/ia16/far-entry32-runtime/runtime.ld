/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
OUTPUT_FORMAT(binary)
ENTRY(_start)
SECTIONS {
  . = 0x100;
  .text : { *(.start) *(.text*) *(.fartext .fartext.*) }
  .data : { *(.rodata*) *(.data*) }
  .bss : { *(.bss*) *(COMMON) }

  foreign_entry_offset = foreign_entry;
  foreign_entry_stack_top = foreign_entry_stack + 2040;

  ASSERT(_start == 0x100, "COM entry moved")
  ASSERT(foreign_entry_offset <= 0xffff, "foreign entry exceeds near segment")
  ASSERT(foreign_entry_stack_top <= 0xffff, "entry stack exceeds segment")
  ASSERT(. <= 0x10000, "COM payload exceeds one segment")
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
