# REQUIRES: x86
# RUN: split-file %s %t
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj %t/input.s -o %t/input.o
# RUN: ld.lld -m elf_ia16 --oformat=mz -e _start -Ttext=0 %t/input.o -o %t/zero.exe
# RUN: od -An -tx2 -j20 -N4 %t/zero.exe | FileCheck %s --check-prefix=ZERO
# RUN: ld.lld -m elf_ia16 --oformat=mz -e 0x28 -Ttext=0 %t/input.o -o %t/numeric.exe
# RUN: od -An -tx2 -j20 -N4 %t/numeric.exe | FileCheck %s --check-prefix=ZERO
# RUN: ld.lld -m elf_ia16 --oformat=mz -e _start -Ttext=0x100 %t/input.o -o %t/offset.exe
# RUN: od -An -tx2 -j20 -N4 %t/offset.exe | FileCheck %s --check-prefix=OFFSET
# RUN: od -An -tx1 -j288 -N4 %t/offset.exe | FileCheck %s --check-prefix=PAYLOAD
# RUN: ld.lld -m elf_ia16 --oformat=mz -T %t/split.ld %t/input.o -o %t/split.exe
# RUN: od -An -tx2 -j20 -N4 %t/split.exe | FileCheck %s --check-prefix=SPLIT
# RUN: ld.lld -m elf_ia16 --oformat=mz -e 0x28 -T %t/split.ld %t/input.o -o %t/split-numeric.exe
# RUN: od -An -tx2 -j20 -N4 %t/split-numeric.exe | FileCheck %s --check-prefix=SPLIT
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj %t/segment.s -o %t/segment.o
# RUN: ld.lld -m elf_ia16 --oformat=mz -T %t/physical.ld %t/segment.o -o %t/physical.exe
# RUN: od -An -tx2 -j20 -N4 %t/physical.exe | FileCheck %s --check-prefix=PHYSICAL
# RUN: od -An -tx1 -j288 -N3 %t/physical.exe | FileCheck %s --check-prefix=SEGMENT
# RUN: od -An -tx2 -j544 -N2 %t/physical.exe | FileCheck %s --check-prefix=DATA
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj %t/multiple.s -o %t/multiple.o
# RUN: ld.lld -m elf_ia16 --oformat=mz -T %t/multiple.ld -e 0x20 %t/multiple.o -o %t/multiple.exe
# RUN: od -An -tx2 -j20 -N4 %t/multiple.exe | FileCheck %s --check-prefix=MULTIPLE

## IP is a linked near-code offset, not the low nibble of a linear address.
## Normalizing _start to another CS silently breaks the indirect near call.
# ZERO: 0028 0000
# OFFSET: 0128 0000
# PAYLOAD: 90 90 90 90
# SPLIT: 0028 0010
# PHYSICAL: 0000 0010
# SEGMENT: b8 20 00
# DATA: 1234
# MULTIPLE: 0020 0010

#--- input.s
.code16
.section .text,"ax",@progbits
.fill 40,1,0x90
.globl _start
_start:
  movw $callee, %ax
  callw *%ax
  hlt
callee:
  retw
.section .data,"aw",@progbits
.word 0x1234

#--- split.ld
ENTRY(_start)
SECTIONS {
  .data 0 : AT(0) { *(.data) }
  "__dgroup!" = 0;
  .stack 2 (NOLOAD) : AT(2) { . += 0x7e; __stack_end = .; }
  .text 0 : AT(0x100) { *(.text) }
}

## Physical LMAs are relative to the DOS load module, including initial gaps.
## Trimming the gap would invalidate both the CS and the SEG16 data reference.
#--- segment.s
.code16
.text
.globl _start
_start:
  movw $__DGROUP__@SEG16, %ax
  hlt
.data
.word 0x1234

#--- physical.ld
ENTRY(_start)
SECTIONS {
  .text 0 : AT(0x100) { *(.text) }
  "__dgroup!" = 0x200;
  __dgroup_alias = __DGROUP__;
  ASSERT(__dgroup_alias == 0x200, "DGROUP alias was finalized too early")
  .data 0 : AT(0x200) { *(.data) }
  .stack 2 (NOLOAD) : AT(0x202) { . += 0x7e; __stack_end = .; }
}

#--- multiple.s
.code16
.section .first,"ax",@progbits
hlt
.section .second,"ax",@progbits
.globl _start
_start:
hlt

#--- multiple.ld
SECTIONS {
  .first 0 : AT(0) { *(.first) }
  .second 0x20 : AT(0x120) { *(.second) }
}
