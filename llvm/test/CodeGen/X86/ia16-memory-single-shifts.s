# RUN: llvm-mc -triple=ia16-none-elf -mcpu=8086 -show-encoding %s | FileCheck %s
# RUN: llvm-mc -triple=ia16-none-omf -mcpu=8086 -filetype=obj %s -o %t.obj
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 --defsym BAD=1 -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=BAD
# BAD-COUNT-2: error: instruction requires: 80186 or later
#
# A displacement is not a shift count. These compiler-rt spellings must use
# 8086 D0/D1 encodings before the ISA floor is checked.
.ifdef BAD
 shlw $2, -4(%bp)
 rclw $2, -2(%bp)
.else
# CHECK: encoding: [0xd1,0x66,0xfc]
 shlw $1, -4(%bp)
# CHECK: encoding: [0xd1,0x56,0xfe]
 rclw $1, -2(%bp)
# CHECK: encoding: [0xd0,0x2f]
 shrb $1, (%bx)
.endif
