# RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s | FileCheck %s

# With the optional register prefix disabled, a bare d1 operand remains a symbol.
# CHECK: muls.l d1:l, %d0
# CHECK-SAME: encoding: [0x4c,0x39,0x08,0x00,A,A,A,A]
# CHECK-NEXT: {{ *}};   fixup {{.*}}value: d1, kind: FK_Data_4
muls.l d1, %d0
