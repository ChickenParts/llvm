# REQUIRES: vax
# RUN: llvm-mc -filetype=obj -triple=vax-unknown-elf %s -o %t.o
# RUN: llvm-readobj -r %t.o | FileCheck %s
# RUN: llvm-objdump -d %t.o | FileCheck %s --check-prefix=DISASM

# CHECK: R_VAX_PC8 {{.*}} target1
# CHECK: R_VAX_PC16 {{.*}} target2
# CHECK: R_VAX_PC32 {{.*}} myfunc

# DISASM: brb
# DISASM: brw
# DISASM: calls
# DISASM: ret
# DISASM: movl
# DISASM: addl3
# DISASM: mtpr
# DISASM: mfpr

  .text
func_brb:
  brb target1
func_brw:
  brw target2
func_calls:
  calls $2, myfunc
func_ret:
  ret
func_mov:
  movl %r1, %r2
func_add:
  addl3 %r1, %r2, %r3
func_mtpr:
  mtpr $31, $18
func_mfpr:
  mfpr $18, %r0
