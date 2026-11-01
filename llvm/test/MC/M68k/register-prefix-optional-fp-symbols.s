# RUN: llvm-mc -triple=m68k -mcpu=M68040 -mattr=+isa-68881 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s | FileCheck %s

# Regression for #189: names beginning with fp that are not registers remain
# ordinary symbols when the register prefix is optional.
# CHECK: move.l fp_source, %d0
# CHECK-SAME: encoding: [0x20,0x39,A,A,A,A]
# CHECK-NEXT: {{ *}}|   fixup {{.*}}value: fp_source, kind: FK_Data_4
move.l fp_source,%d0

# A symbol expression with an addend must follow the same path.
# CHECK: move.l fp_table+4, %d1
# CHECK-SAME: encoding: [0x22,0x39,A,A,A,A]
# CHECK-NEXT: {{ *}}|   fixup {{.*}}value: fp_table+4, kind: FK_Data_4
move.l fp_table+4,%d1

# Exercise the original FPSP label shape as a branch target.
# CHECK: bra fpsp_done
bra fpsp_done
fpsp_done:
nop

# Explicit valid FP controls and aliases must remain registers.
# CHECK: fmove.l %fpcr, %d0
# CHECK-SAME: encoding: [0xf2,0x00,0xb0,0x00]
fmove.l %fpcr,%d0
# CHECK: fmove.l %fpcr, %d0
# CHECK-SAME: encoding: [0xf2,0x00,0xb0,0x00]
fmove.l %fpc,%d0
# CHECK: fmove.l %fpsr, %d1
# CHECK-SAME: encoding: [0xf2,0x01,0xa8,0x00]
fmove.l %fpsr,%d1
# CHECK: fmove.l %fpsr, %d1
# CHECK-SAME: encoding: [0xf2,0x01,0xa8,0x00]
fmove.l %fps,%d1
# CHECK: fmove.l %fpiar, %d2
# CHECK-SAME: encoding: [0xf2,0x02,0xa4,0x00]
fmove.l %fpiar,%d2
# CHECK: fmove.l %fpiar, %d2
# CHECK-SAME: encoding: [0xf2,0x02,0xa4,0x00]
fmove.l %fpi,%d2

# Valid FP data registers still parse as registers as well.
# CHECK: fmove.x %fp7, %fp0
fmove.x %fp7,%fp0
