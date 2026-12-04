# REQUIRES: x86
# RUN: split-file %s %t
# RUN: llvm-mc -filetype=obj -triple=i386-none-elf %t/image.s -o %t/image.o
# RUN: ld.lld -m elf_i386 --oformat=le -T %t/image.ld -o %t/image.vxd %t/image.o
# RUN: od -An -v -t x1 -N 2 %t/image.vxd | FileCheck %s --check-prefix=MZ
# RUN: od -An -v -t x1 -j 64 -N 48 %t/image.vxd | FileCheck %s --check-prefix=HEADER
# RUN: od -An -v -t x4 -j 236 -N 96 %t/image.vxd | FileCheck %s --check-prefix=OBJECTS
# RUN: od -An -v -t x1 -j 332 -N 16 %t/image.vxd | FileCheck %s --check-prefix=PAGES
# RUN: od -An -v -t x1 -j 4096 -N 5 %t/image.vxd | FileCheck %s --check-prefix=TEXT
# RUN: od -An -v -t x1 -j 12288 -N 4 %t/image.vxd | FileCheck %s --check-prefix=DATA
# RUN: not ld.lld -m elf_i386 --oformat=le -T %t/image.ld -pie %t/image.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=STATIC
# RUN: not ld.lld -m elf_i386 --oformat=le -T %t/bad.ld %t/image.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=LMA

# MZ: 4d 5a
# HEADER:      4c 45 00 00 00 00 00 00 02 00 04 00 01 00 00 00
# HEADER-NEXT: 00 80 03 00 04 00 00 00 01 00 00 00 00 00 00 00
# HEADER-NEXT: 00 00 00 00 00 00 00 00 00 10 00 00 04 00 00 00
# OBJECTS:      00000005 c0110000 00002045 00000001
# OBJECTS-NEXT: 00000001 00000000 00000001 c0111000
# OBJECTS-NEXT: 00002041 00000002 00000001 00000000
# OBJECTS-NEXT: 00000004 c0112000 00002043 00000003
# OBJECTS-NEXT: 00000001 00000000 00000004 c0113000
# OBJECTS-NEXT: 00002043 00000004 00000001 00000000
# PAGES: 00 00 01 00 00 00 02 00 00 00 03 00 00 00 00 03
# TEXT: b8 00 20 11 c0
# DATA: 00 30 11 00
# STATIC: --oformat=le requires a static i386 executable
# LMA: LE section .text must map to LMA = VMA - 0xc0000000

#--- image.s
.globl _start
.text
_start:
  movl $data, %eax
.section .rodata,"a"
.byte 0x42
.data
data:
.long bss_physical
.bss
bss:
.space 4

#--- image.ld
ENTRY(_start)
SECTIONS {
  .text 0xc0110000 : AT(0x110000) { *(.text) }
  .rodata 0xc0111000 : AT(0x111000) { *(.rodata) }
  .data 0xc0112000 : AT(0x112000) { *(.data) }
  .bss 0xc0113000 (NOLOAD) : AT(0x113000) { *(.bss) }
  bss_physical = LOADADDR(.bss);
}

#--- bad.ld
ENTRY(_start)
SECTIONS {
  .text 0xc0110000 : AT(0x100000) { *(.text) }
}
