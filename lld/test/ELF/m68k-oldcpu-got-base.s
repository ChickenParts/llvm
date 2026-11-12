# RUN: llvm-mc -filetype=obj -triple=m68k-linux-gnu -mcpu=M68000 %s -o %t.o
# RUN: ld.lld --section-start=.text=0x10000 --section-start=.got=0x40000 -e start %t.o -o %t
# RUN: llvm-objdump -d %t | FileCheck %s
# RUN: llvm-readelf -s %t | FileCheck %s --check-prefix=GOT

# A 68000-compatible GOT-base sequence with the GOT outside signed 16-bit
# range. LEA captures 0x10002; the addend compensates for the relocation
# field being four bytes later, so the sum must equal 0x40000.
# CHECK: 10000: 41 fa 00 00
# CHECK-NEXT: 10004: d1 fc 00 02 ff fe
# GOT: 00040000 {{.*}} _GLOBAL_OFFSET_TABLE_
.text
.globl start
start:
  lea (0,%pc), %a0
  adda.l #_GLOBAL_OFFSET_TABLE_@GOTPCREL+4, %a0
  rts
.data
.long start@GOTOFF
