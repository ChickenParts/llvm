# REQUIRES: m68k
# RUN: llvm-mc -triple=m68k -filetype=obj %s -o %t.o
# RUN: ld.lld --got=multigot --image-base=0 --section-start=.text=0x1000 --section-start=.got=0x3000 --section-start=.data=0x5000 --section-start=.tdata=0x6000 %t.o -o %t.exe
# RUN: llvm-objdump -s -j .text -j .got %t.exe | FileCheck %s
# RUN: ld.lld --got=multigot -pie --image-base=0 --section-start=.text=0x1000 --section-start=.got=0x3000 --section-start=.data=0x5000 --section-start=.tdata=0x6000 %t.o -o %t.pie
# RUN: llvm-objdump -s -j .text -j .got %t.pie | FileCheck %s
# RUN: llvm-readobj -r %t.pie | FileCheck --check-prefix=PIE %s
# CHECK: Contents of section .text:
# CHECK-NEXT: 1000 00002028 fff4fff8 fffc0000 0008
# CHECK: Contents of section .got:
# CHECK: 3010 ffff8000 ffff9000 00005000 00005000
# CHECK-NEXT: 3020 00005004 ffff9000 00000001 ffff8000
# CHECK-NEXT: 3030 00000001 00000000
# PIE: 0x301C R_68K_RELATIVE - 0x5000
# PIE: 0x3020 R_68K_RELATIVE - 0x5004
.text
.globl _start
_start:
.long _GLOBAL_OFFSET_TABLE_@GOTPCREL
.word local@GOTOFF
.word global@GOTOFF
.word tls@GOTTPOFF
.word tls@TLSGD
.word tls@TLSLDM
.data
.hidden local
local: .long 5
.globl global
global: .long 6
.section .tdata,"awT",@progbits
.globl tls
.type tls,@tls_object
tls: .long 0
