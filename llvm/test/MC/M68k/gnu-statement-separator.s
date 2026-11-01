# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -filetype=obj %s -o %t
# RUN: llvm-readobj --symbols --sections %t | FileCheck %s
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -show-encoding %s | FileCheck %s --check-prefix=ASM

.text
.globl proc; .type proc,@function; proc:; .cfi_startproc
nop; nop | GNU comment after two instructions
.cfi_endproc; .size proc,.-proc
# CHECK: Name: proc
# CHECK: Size: 4
# CHECK: Binding: Global
# CHECK: Type: Function
# ASM: nop
# ASM-NEXT: nop
