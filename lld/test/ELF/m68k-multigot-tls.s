# REQUIRES: m68k
# RUN: llvm-mc -triple=m68k -filetype=obj %s -o %t.o
# RUN: ld.lld --got=multigot -shared --section-start=.text=0x1000 --section-start=.got=0x3000 --section-start=.data=0x5000 %t.o -o %t.so
# RUN: llvm-objdump -s -j .text -j .got %t.so | FileCheck --check-prefix=DATA %s
# RUN: llvm-readobj -r %t.so | FileCheck --check-prefix=REL %s
# RUN: ld.lld --got=multigot -shared --no-apply-dynamic-relocs --section-start=.text=0x1000 --section-start=.got=0x3000 --section-start=.data=0x5000 %t.o -o %t.noapply.so
# RUN: llvm-objdump -s -j .text -j .got %t.noapply.so | FileCheck --check-prefix=DATA %s
# RUN: ld.lld --got=multigot -shared --pack-dyn-relocs=relr --section-start=.text=0x1000 --section-start=.got=0x3000 --section-start=.data=0x5000 %t.o -o %t.relr.so
# RUN: llvm-objdump -s -j .text -j .got %t.relr.so | FileCheck --check-prefix=DATA %s

## The GOTPC value is 0x302c - 0x1000. The following slot offsets point to
## 0x3020, 0x3024, 0x3028, 0x302c and 0x3034 respectively.
# DATA: Contents of section .text:
# DATA-NEXT: 1000 0000202c fff4fff8 fffc0000 0008
# DATA: Contents of section .got:
# DATA: 3020 00000000 00005000 00000000 00000000
# REL: 0x3024 R_68K_RELATIVE - 0x5000
# REL: 0x3034 R_68K_TLS_DTPMOD32 - 0x0
# REL: 0x3020 R_68K_GLOB_DAT shared 0x0
# REL: 0x3028 R_68K_TLS_TPREL32 tls 0x0
# REL: 0x302C R_68K_TLS_DTPMOD32 tls 0x0
# REL: 0x3030 R_68K_TLS_DTPREL32 tls 0x0
.text
.globl f
f:
.long _GLOBAL_OFFSET_TABLE_@GOTPCREL
.word shared@GOTOFF
.word local+17@GOTOFF
.word tls@GOTTPOFF
.word tls@TLSGD
.word tls@TLSLDM
.data
.hidden local
local: .long 5
.globl shared
.type shared,@object
.globl tls
.type tls,@tls_object
