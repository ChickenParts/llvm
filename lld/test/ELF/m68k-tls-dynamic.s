# REQUIRES: m68k
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t.o
# RUN: ld.lld -shared %t.o -o %t.so
# RUN: llvm-readobj -r --dynamic-table %t.so | FileCheck %s
# RUN: llvm-objdump -s -j .got %t.so | FileCheck --check-prefix=GOT %s
# CHECK: FLAGS {{.*}}STATIC_TLS
# CHECK: R_68K_TLS_DTPMOD32 - 0x0
# CHECK: R_68K_TLS_DTPMOD32 - 0x0
# CHECK: R_68K_TLS_TPREL32 - 0x4
# CHECK: R_68K_TLS_DTPMOD32 external 0x0
# CHECK: R_68K_TLS_DTPREL32 external 0x0
# CHECK: R_68K_TLS_TPREL32 external 0x0
# GOT: ffff8004
.text
.globl start
start:
 move.l (local@GOTTPOFF,%a0),%a2
 move.l (external@GOTTPOFF,%a0),%a2
 lea (local@TLSGD,%a0),%a0
 lea (external@TLSGD,%a0),%a0
 lea (local@TLSLDM,%a0),%a0
 move.l (local@TLSLD,%a0),%d0
.section .tdata,"awT",@progbits
.hidden local
.type local,@tls_object
.long 0
local: .long 0
.globl external
.type external,@tls_object
