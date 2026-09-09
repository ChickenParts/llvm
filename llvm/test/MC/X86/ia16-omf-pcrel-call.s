## Verify the MC OMF object writer emits Displacement=0 (not -2) for a
## PC-relative near CALL fixup.  Previously the writer leaked the MC
## framework's `-size_of_field` adjustment into the OMF FIXUPP, which
## the linker then double-counted (subtracting another 2 in the OMF→ELF
## reloc translation), causing every external near CALL to land 2 bytes
## before its target — exactly on the previous function's RET.

# REQUIRES: x86-registered-target

# RUN: llvm-mc -filetype=obj -triple=ia16-pc-msdos-omf %s -o %t.omf
# RUN: llvm-objdump --reloc %t.omf | FileCheck %s

# CHECK: RELOCATION RECORDS FOR [.text]:
# CHECK:      OFFSET16_REL  callee{{$}}
# CHECK-NOT:  OFFSET16_REL  callee+0xfffffffe

.section .text,"ax",@progbits
.globl caller
.extern callee
caller:
  call callee
  retw
