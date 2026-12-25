/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
OUTPUT_FORMAT(elf32-i386)
ENTRY(_start)
SECTIONS {
  . = 0;
  .start : { *(.start) }
  .text : { *(.text*) }
  .old60 0x0900 : { *(.old60) }
  .nested60 0x0940 : { *(.nested60) }
  .old61 0x0a00 : { *(.old61) }
  .nested61 0x0a40 : { *(.nested61) }
  .old_common 0x0a80 : { *(.old_common) }
  .rodata : { *(.rodata*) }
  .data : { *(.data*) }
  .bss : { *(.bss*) *(COMMON) }
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
  ASSERT(SIZEOF(.start) < 0x0800,
         "IA16 tailchain fixture startup overlaps vector targets")
  ASSERT(SIZEOF(.old60) < 0x0040,
         "IA16 tailchain fixture vector 60 target overlaps nested target")
  ASSERT(SIZEOF(.nested60) < 0x00c0,
         "IA16 tailchain fixture nested vector 60 target overlaps vector 61")
  ASSERT(SIZEOF(.old61) < 0x0040,
         "IA16 tailchain fixture vector 61 target overlaps nested target")
  ASSERT(SIZEOF(.nested61) < 0x0040,
         "IA16 tailchain fixture nested vector 61 target overlaps common target")
  ASSERT(. < 0x2000,
         "IA16 tailchain fixture exceeds boot loader transfer buffer")
}
