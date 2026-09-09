# REQUIRES: x86-registered-target
# RUN: llvm-mc -triple=ia16-pc-msdos-omf -filetype=obj %s -o %t.o
# RUN: llvm-nm %t.o | FileCheck %s
# RUN: llvm-nm --undefined-only %t.o | FileCheck %s --check-prefix=UNDEF

.text
.globl function
function:
  callw external
  retw
.data
.globl data
data:
  .word 7
.bss
.globl zero
zero:
  .zero 2

# CHECK-DAG: D data
# CHECK-DAG: U external
# CHECK-DAG: T function
# CHECK-DAG: B zero
# UNDEF: U external
# UNDEF-NOT: data
# UNDEF-NOT: function
# UNDEF-NOT: zero
