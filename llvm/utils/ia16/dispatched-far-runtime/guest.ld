/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
ENTRY(_start)
SECTIONS {
  . = 0x100;
  .text : { *(.start) *(.text*) }
  .data : { *(.rodata*) *(.data*) }
  .bss : { *(.bss*) *(COMMON) }
  .slots (NOLOAD) : {
    . = ALIGN(16);
    slots_bottom = .;
    . += 4 * 512;
    slots_top = .;
  }
  entry_offset = dispatch;
  ASSERT(_start == 0x100, "COM entry moved")
  ASSERT(. < 0xf000, "COM payload overlaps monitor stack")
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
