# REQUIRES: vax-registered-target
# RUN: echo '0xbb 0x8f 0x40 0x00 0xba 0x8f 0xff 0xff' | llvm-mc -triple=vax-unknown-elf -disassemble | FileCheck %s --check-prefix=MASK
# RUN: echo '0xfb 0x8f 0x41 0x00 0x00 0x00 0xc4 0xe8 0x03' | llvm-mc -triple=vax-unknown-elf -disassemble | FileCheck %s --check-prefix=CALL
# RUN: echo '0xbb 0x8f 0x01' | llvm-mc -triple=vax-unknown-elf -disassemble 2>&1 | FileCheck %s --check-prefix=TRUNC
# RUN: echo '0xfb 0x8f 0x41 0x00' | llvm-mc -triple=vax-unknown-elf -disassemble 2>&1 | FileCheck %s --check-prefix=TRUNC

# MASK: pushr $64
# MASK: popr $-1
# CALL: calls $65, 1000(%r4)
# TRUNC: warning: invalid instruction encoding
