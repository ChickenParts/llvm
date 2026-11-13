# RUN: llvm-mc -triple=m68k-linux-gnu -filetype=obj %s -o %t
# RUN: llvm-readobj --unwind %t | FileCheck %s
# RUN: llvm-mc -triple=m68k-apple-nextstep -filetype=asm %s | FileCheck %s --check-prefix=NEXT
# CHECK: return_address_register: 24
# CHECK: DW_CFA_def_cfa: reg15 +4
# CHECK: DW_CFA_offset: reg24 -4
# CHECK: DW_CFA_offset: reg16 -12
# CHECK: DW_CFA_offset: reg22 -24
# NEXT: .cfi_offset %fp0, -12
# NEXT: .cfi_offset %fp6, -24
.text
foo:
.cfi_startproc
.cfi_offset %fp0, -12
.cfi_offset %fp6, -24
rts
.cfi_endproc
