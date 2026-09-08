# RUN: not llvm-mc -triple ia16-none-elf -mcpu=80186 -filetype=null %s 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: llvm-mc -triple ia16-none-elf -mcpu=80286 -filetype=obj %s -o /dev/null

# ERR-COUNT-2: error: instruction requires: 80286 or later

arplw %ax, %bx
clts
