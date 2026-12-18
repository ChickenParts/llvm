/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
ENTRY(_start)
SECTIONS {
  . = 0x10000;
  .text : { *(.start) *(.text*) *(.rodata*) *(.data*) }
  .v86 0x11000 : { *(.v86) }
  .bss (NOLOAD) : { *(.bss*) *(COMMON) }
  v86_stack_top = ring0_stack + 4096;
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
  ASSERT(ADDR(.text) + SIZEOF(.text) <= ADDR(.v86), "monitor overlaps V86 code")
  ASSERT(ADDR(.bss) + SIZEOF(.bss) < 0x50000, "monitor overlaps V86 stack")
}
