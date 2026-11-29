# RUN: llvm-mc -triple=m68k-linux -mcpu=M68020 -filetype=obj %s -o %t
# RUN: llvm-readobj --relocations --hex-dump=.text %t | FileCheck %s
# GNU preserves the local symbol for the address-register relocation and
# resolves a same-section PC form as a displacement.
.text
local:
# CHECK: 0x4 R_68K_GOTOFF32 local 0x0
move.l local@GOT.l(%a5), -(%sp)
# CHECK-NOT: R_68K_GOTOFF32 local
# CHECK: 0x00000000 2f350170 00000000 203b0170 fffffff6
move.l local@GOT.l(%pc), %d0
