# RUN: llvm-mc -triple=m68k -show-encoding %s | FileCheck %s

# NXP M68000 Family PRM 4-7: ADDA.W sign-extends the source word and does
# not alter condition codes. Its source supports all effective addresses.
# CHECK: adda.w (-32,%a6), %a0
# CHECK-SAME: encoding: [0xd0,0xee,0xff,0xe0]
adda.w -32(%a6), %a0

# Register EAs use the low source word and still write a full address register.
# CHECK: adda.w %d0, %a1
# CHECK-SAME: encoding: [0xd2,0xc0]
adda.w %d0, %a1
# CHECK: adda.w %a1, %a2
# CHECK-SAME: encoding: [0xd4,0xc9]
adda.w %a1, %a2
