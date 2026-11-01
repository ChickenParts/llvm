# RUN: llvm-mc -triple=m68k-linux-gnu -filetype=obj %s | llvm-readobj -r - | FileCheck %s

.data
.long 0
local:
.long 0
.text
move.l #local@GOTOFF, %d0
# CHECK: R_68K_GOTOFF32 local 0x0

move.l (local@GOTPCREL,%pc), %a0
# CHECK: R_68K_GOTPCREL16 local 0x0
