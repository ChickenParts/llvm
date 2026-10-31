/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
ENTRY(_start)
SECTIONS {
 .text 0 : AT(0) { *(.text.start) *(.text .text.* .fartext .fartext.*) }
 .data 0 : AT(ALIGN(SIZEOF(.text), 16)) { *(.data .rodata .rodata.*) }
 .stack 0x100 (NOLOAD) : AT(LOADADDR(.data)+0x100) {
  . += 0x1000;
  __stack_end = .;
 }
}
