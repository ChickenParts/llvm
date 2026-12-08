# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80186 -show-encoding %s | FileCheck %s
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=i386 -show-encoding %s | FileCheck %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null %s 2>&1 | FileCheck %s --check-prefix=REJECT
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=v30 -filetype=obj -o /dev/null %s 2>&1 | FileCheck %s --check-prefix=REJECT

# CHECK: ud2{{.*}}encoding: [0x0f,0x0b]
# REJECT: error: instruction requires: an Intel 80186 or later
ud2
