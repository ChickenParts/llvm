# REQUIRES: m68k
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t.o
# RUN: ld.lld -shared --section-start=.dynamic=0x2040 --section-start=.got=0x3000 %t.o -o %t.so
# RUN: llvm-objdump -s -j .got %t.so | FileCheck %s
# RUN: llvm-readelf -r %t.so | FileCheck %s --check-prefix=RELA
# RUN: ld.lld -pie -e bootstrap --section-start=.dynamic=0x2040 --section-start=.got=0x3000 %t.o -o %t.pie
# RUN: llvm-objdump -s -j .got %t.pie | FileCheck %s

## The loader reads _DYNAMIC's link-time address from GOT[0] before applying
## any dynamic relocations. The first regular symbol slot must follow it.
# CHECK: Contents of section .got:
# CHECK-NEXT: 3000 00002040
# RELA-NOT: 00003000
# RELA: 00003004 {{.*}} R_68K_RELATIVE
# RELA-NOT: 00003000

.globl bootstrap
bootstrap:
  lea (_GLOBAL_OFFSET_TABLE_@GOTPC,%pc), %a0
  move.l (datum@GOTOFF,%a0), %d0
  rts

.data
.hidden datum
datum:
  .long 42
