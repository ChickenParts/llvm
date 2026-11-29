# REQUIRES: m68k
# RUN: llvm-mc -triple=m68k -filetype=obj %s -o %t.o
# RUN: ld.lld -shared --section-start=.text=0x1000 --section-start=.got=0x2000 --section-start=.data=0x3000 --section-start=.dynamic=0x5000 %t.o -o %t.so
# RUN: llvm-objdump -s -j .text %t.so | FileCheck --check-prefix=DYNAMIC %s
# RUN: llvm-readobj -r %t.so | FileCheck --check-prefix=RELOC %s
# RUN: llvm-objdump -s -j .got %t.so | FileCheck --check-prefix=BOOTSTRAP %s
# RUN: ld.lld -shared --no-apply-dynamic-relocs --section-start=.text=0x1000 --section-start=.got=0x2000 --section-start=.data=0x3000 --section-start=.dynamic=0x5000 %t.o -o %t.noapply.so
# RUN: llvm-objdump -s -j .got %t.noapply.so | FileCheck --check-prefix=BOOTSTRAP %s
# RUN: ld.lld -shared --apply-dynamic-relocs --check-dynamic-relocations --section-start=.text=0x1000 --section-start=.got=0x2000 --section-start=.data=0x3000 --section-start=.dynamic=0x5000 %t.o -o %t.apply.so
# RUN: llvm-objdump -s -j .got %t.apply.so | FileCheck --check-prefix=BOOTSTRAP %s
# RUN: ld.lld -shared --pack-dyn-relocs=relr --section-start=.text=0x1000 --section-start=.got=0x2000 --section-start=.data=0x3000 --section-start=.dynamic=0x5000 %t.o -o %t.relr.so
# RUN: llvm-objdump -s -j .got %t.relr.so | FileCheck --check-prefix=BOOTSTRAP %s
# RUN: ld.lld --image-base=0 --section-start=.text=0x1000 --section-start=.got=0x2000 --section-start=.data=0x3000 --defsym external=0x4000 %t.o -o %t.exe
# RUN: llvm-objdump -s -j .text -j .got %t.exe | FileCheck --check-prefixes=TEXT,STATIC %s

## Both GOT-relative and PC-relative references point to a GOT slot, including
## for the hidden symbol. The dynamic loader initializes those slots.
# TEXT: Contents of section .text:
# TEXT-NEXT: 1000 202d0004 202d0000 207a0ffa 207a0ff2
# DYNAMIC: Contents of section .text:
# DYNAMIC-NEXT: 1000 202d0008 202d0004 207a0ffe 207a0ff6
# STATIC: Contents of section .got:
# STATIC-NEXT: 2000 00004000 00003000
# BOOTSTRAP: 2000 00005000 00000000 00003000
# RELOC: 0x2008 R_68K_RELATIVE - 0x3000
# RELOC: 0x2004 R_68K_GLOB_DAT external 0x0
.text
.globl _start
_start:
 move.l (local+4@GOTOFF,%a5),%d0
 move.l (external@GOTOFF,%a5),%d0
 move.l (local@GOTPCREL,%pc),%a0
 move.l (external@GOTPCREL,%pc),%a0
.data
.hidden local
local: .long 123
