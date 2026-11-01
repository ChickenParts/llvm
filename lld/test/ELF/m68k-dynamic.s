# REQUIRES: m68k
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t.o
# RUN: ld.lld -shared --section-start=.plt=0x1000 --section-start=.got.plt=0x3000 %t.o -o %t.so
# RUN: llvm-readobj -r --dynamic-table %t.so | FileCheck %s
# RUN: llvm-objdump -s -j .plt -j .got.plt %t.so | FileCheck --check-prefix=PLT %s
# RUN: ld.lld -shared -z now %t.o -o %t.now.so
# RUN: llvm-readobj -r --dynamic-table %t.now.so | FileCheck --check-prefix=NOW %s
# RUN: ld.lld -pie -e call %t.o --unresolved-symbols=ignore-all -o %t.pie
# RUN: llvm-readobj --file-headers -r %t.pie | FileCheck --check-prefix=PIE %s
# RUN: not ld.lld -shared -z rel %t.o -o /dev/null 2>&1 | FileCheck --check-prefix=REL %s

# CHECK: RELAENT   12 (bytes)
# CHECK: JMPREL
# CHECK: PLTGOT    0x3000
# CHECK: PLTREL    RELA
# CHECK: R_68K_RELATIVE -
# CHECK: R_68K_GLOB_DAT external
# CHECK: R_68K_32 external
# CHECK: R_68K_JMP_SLOT function
# PLT: Contents of section .plt:
# PLT-NEXT: 1000 2f3b0170 00002002 4efb0171 00001ffe
# PLT-NEXT: 1010 00000000 4efb0171 00001ff6 2f3c0000
# PLT-NEXT: 1020 000060ff ffffffdc
# PLT: Contents of section .got.plt:
# PLT: 3000 {{........}} 00000000 00000000 0000101c
# NOW: BIND_NOW
# NOW: R_68K_JMP_SLOT function
# PIE: Type: SharedObject
# PIE: R_68K_RELATIVE -
# REL: M68k requires RELA dynamic relocations

.text
.globl call
call:
  move.l (external@GOTOFF,%a5), %d0
  bsr.l function@PLT
.data
.hidden local
local: .long 0
.long local
.long external
