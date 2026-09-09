# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80286 -show-encoding %s | FileCheck %s --check-prefix=BYTES
# RUN: not llvm-mc -triple ia16-none-elf -mcpu=80186 -filetype=null %s 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: llvm-mc -triple ia16-none-elf -mcpu=80286 -filetype=obj %s -o /dev/null

# ERR-COUNT-2: error: instruction requires: 80286 or later

arpl %ax, %bx
clts

# BYTES: arpl {{.*}}encoding: [0x63,0xc3]
# BYTES: clts {{.*}}encoding: [0x0f,0x06]
