# RUN: not llvm-mc -triple=ia16-none-elf -filetype=null %s 2>&1 | FileCheck %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=generic -filetype=null %s 2>&1 | FileCheck %s

# An omitted or generic IA-16 CPU must mean the strict 8086 baseline.
sete %al

# CHECK: error: instruction requires: 80386 or later
