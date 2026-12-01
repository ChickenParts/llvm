/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
OUTPUT_FORMAT(binary)
ENTRY(_start)
SECTIONS {
  . = 0x100;
  .text : { *(.start) *(.text*) *(.fartext .fartext.*) }
  .data : { *(.rodata*) *(.data*) }
  .bss : { *(.bss*) *(COMMON) }

  foreign_entry_offset = foreign_entry;
  foreign_entry_stack_top = foreign_stack + 8 + 2040;
  monitor_stack_bottom = monitor_stack + 8;
  monitor_stack_top = monitor_stack + 8 + 512;
  terminal_landing_offset = terminal_landing;
  terminal_worker_offset = terminal_worker;

  ASSERT(_start == 0x100, "COM entry moved")
  ASSERT((foreign_stack & 15) == 0, "foreign stack guard alignment changed")
  ASSERT((monitor_stack & 15) == 0, "monitor stack guard alignment changed")
  ASSERT((terminal_stack & 15) == 0, "terminal area alignment changed")
  ASSERT((terminal_stack + 16) <= 0xffd5, "terminal scratch offset wraps")
  ASSERT(foreign_entry_offset <= 0xffff, "foreign entry exceeds near segment")
  ASSERT(terminal_landing_offset <= 0xffff, "landing exceeds near segment")
  ASSERT(. <= 0x10000, "COM payload exceeds one segment")
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
