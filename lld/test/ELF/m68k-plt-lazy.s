# REQUIRES: m68k
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t.o
# RUN: ld.lld -shared --section-start=.plt=0x1000 --section-start=.got.plt=0x3000 %t.o -o %t.so
# RUN: llvm-readobj -r %t.so | FileCheck --check-prefix=RELOC %s
# RUN: llvm-objdump -s -j .plt -j .got.plt %t.so | FileCheck --check-prefix=PLT %s
# RUN: ld.lld -shared -z now --section-start=.plt=0x1000 --section-start=.got.plt=0x3000 %t.o -o %t.now.so
# RUN: llvm-objdump -s -j .plt -j .got.plt %t.now.so | FileCheck --check-prefix=PLT %s

## Each lazy stub pushes the byte offset of its Elf32_Rela, and each GOTPLT
## slot initially points to the corresponding stub before load bias is applied.
# RELOC: 0x300C R_68K_JMP_SLOT first 0x0
# RELOC: 0x3010 R_68K_JMP_SLOT second 0x0
# PLT: Contents of section .plt:
# PLT-NEXT: 1000 2f3b0170 00002002 4efb0171 00001ffe
# PLT-NEXT: 1010 00000000 4efb0171 00001ff6 2f3c0000
# PLT-NEXT: 1020 000060ff ffffffdc 4efb0171 00001fe6
# PLT-NEXT: 1030 2f3c0000 000c60ff ffffffc8
# PLT: Contents of section .got.plt:
# PLT-NEXT: 3000 {{........}} 00000000 00000000 0000101c
# PLT-NEXT: 3010 00001030
.text
.globl _start
_start:
 bsr.l first@PLT
 bsr.l second@PLT
