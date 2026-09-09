# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=null %s 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null %s 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80386 -show-encoding %s | FileCheck %s --check-prefix=BYTES

# A 16-bit data operand does not make a 32-bit address legal before the 386.
# ERR-COUNT-3: error: instruction requires: 80386 or later
movw (%eax), %ax
movw (%ebx,%esi,2), %ax
movw (,%esi,4), %ax

# BYTES: movw {{.*}}encoding: [0x67,0x8b,0x00]
# BYTES: movw {{.*}}encoding: [0x67,0x8b,0x04,0x73]
# BYTES: movw {{.*}}encoding: [0x67,0x8b,0x04,0xb5,0x00,0x00,0x00,0x00]
