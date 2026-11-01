# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k -filetype=obj %t/a.s -o %t/a.o
# RUN: llvm-mc -triple=m68k -filetype=obj %t/b.s -o %t/b.o
# RUN: ld.lld --got=multigot -shared %t/a.o %t/b.o -o %t/out.so
# RUN: llvm-readobj --relocations %t/out.so | FileCheck --check-prefix=CHECK %s
# RUN: llvm-readobj --relocations %t/out.so | FileCheck --check-prefix=DUP %s
# CHECK-COUNT-66: R_68K_GLOB_DAT
# DUP-COUNT-3: R_68K_GLOB_DAT s0_0
# DUP-NOT: R_68K_GLOB_DAT s0_0

## Each file needs 33 byte-offset GOT slots. Together they exceed the signed
## byte range, but each object fits in its own table. Shared external symbols
## force dynamic relocation of every slot.
#--- a.s
.text
.globl f0
f0:
.long _GLOBAL_OFFSET_TABLE_@GOTPCREL
.byte s0_0@GOTOFF
.byte s0_1@GOTOFF
.byte s0_2@GOTOFF
.byte s0_3@GOTOFF
.byte s0_4@GOTOFF
.byte s0_5@GOTOFF
.byte s0_6@GOTOFF
.byte s0_7@GOTOFF
.byte s0_8@GOTOFF
.byte s0_9@GOTOFF
.byte s0_10@GOTOFF
.byte s0_11@GOTOFF
.byte s0_12@GOTOFF
.byte s0_13@GOTOFF
.byte s0_14@GOTOFF
.byte s0_15@GOTOFF
.byte s0_16@GOTOFF
.byte s0_17@GOTOFF
.byte s0_18@GOTOFF
.byte s0_19@GOTOFF
.byte s0_20@GOTOFF
.byte s0_21@GOTOFF
.byte s0_22@GOTOFF
.byte s0_23@GOTOFF
.byte s0_24@GOTOFF
.byte s0_25@GOTOFF
.byte s0_26@GOTOFF
.byte s0_27@GOTOFF
.byte s0_28@GOTOFF
.byte s0_29@GOTOFF
.byte s0_30@GOTOFF
.byte s0_31@GOTOFF
.byte s0_32@GOTOFF
#--- b.s
.text
.globl f1
f1:
.long _GLOBAL_OFFSET_TABLE_@GOTPCREL
.byte s1_0@GOTOFF
.byte s1_1@GOTOFF
.byte s1_2@GOTOFF
.byte s1_3@GOTOFF
.byte s1_4@GOTOFF
.byte s1_5@GOTOFF
.byte s1_6@GOTOFF
.byte s1_7@GOTOFF
.byte s1_8@GOTOFF
.byte s1_9@GOTOFF
.byte s1_10@GOTOFF
.byte s1_11@GOTOFF
.byte s1_12@GOTOFF
.byte s1_13@GOTOFF
.byte s1_14@GOTOFF
.byte s1_15@GOTOFF
.byte s1_16@GOTOFF
.byte s1_17@GOTOFF
.byte s1_18@GOTOFF
.byte s1_19@GOTOFF
.byte s1_20@GOTOFF
.byte s1_21@GOTOFF
.byte s1_22@GOTOFF
.byte s1_23@GOTOFF
.byte s1_24@GOTOFF
.byte s1_25@GOTOFF
.byte s1_26@GOTOFF
.byte s1_27@GOTOFF
.byte s1_28@GOTOFF
.byte s1_29@GOTOFF
.byte s1_30@GOTOFF
.byte s1_31@GOTOFF
.byte s1_32@GOTOFF
.byte s0_0@GOTOFF
