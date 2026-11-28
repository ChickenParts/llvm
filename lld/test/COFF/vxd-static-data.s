# RUN: llvm-mc -triple=i386-pc-windows-msvc -filetype=obj %S/Inputs/vxd-guest/basic.s -o %t-ddb.obj
# RUN: llvm-mc -triple=i386-pc-windows-msvc -filetype=obj %s -o %t-data.obj
# RUN: lld-link /machine:x86 /vxd /nodefaultlib /def:%S/Inputs/vxd-guest/static.def /out:%t.vxd %t-ddb.obj %t-data.obj
# RUN: od -An -v -t x1 -j 0x164 -N 4 %t.vxd | FileCheck %s --check-prefix=DATA
# RUN: od -An -v -t x1 -j 0x174 -N 20 %t.vxd | FileCheck %s --check-prefix=BSS
# RUN: od -An -v -t x1 -j 0x194 -N 4 %t.vxd | FileCheck %s --check-prefix=RDATA

# The LE object table starts at 0x144 and has 24-byte records. The preloaded
# code comes first, followed by .data, .bss, and .rdata. The real-mode Win95
# loader requires shared data objects, including data with no file backing.
# DATA: 23 20 00 00
# BSS: 00 30 00 00 00 00 00 00 23 20 00 00 03 00 00 00
# BSS-NEXT: 00 00 00 00
# RDATA: 21 20 00 00

.data
.long 0x1234

.bss
.space 0x3000

.section .rdata,"dr"
.long 0x5678
