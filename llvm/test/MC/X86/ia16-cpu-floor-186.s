# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80186 -show-encoding %s | FileCheck %s --check-prefix=BYTES
# RUN: not llvm-mc -triple ia16-none-elf -mcpu=8086 -filetype=null %s 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: llvm-mc -triple ia16-none-elf -mcpu=80186 -filetype=obj %s -o /dev/null

# ERR-COUNT-9: error: instruction requires: 80186 or later

pushw $7
enter $8, $0
leave
pusha
popa
imulw $3, %ax, %bx
shlw $4, %ax
insb
outsb

# BYTES: pushw {{.*}}encoding: [0x6a,0x07]
# BYTES: enter {{.*}}encoding: [0xc8,0x08,0x00,0x00]
# BYTES: leave {{.*}}encoding: [0xc9]
# BYTES: pushaw {{.*}}encoding: [0x60]
# BYTES: popaw {{.*}}encoding: [0x61]
# BYTES: imulw {{.*}}encoding: [0x6b,0xd8,0x03]
# BYTES: shlw {{.*}}encoding: [0xc1,0xe0,0x04]
# BYTES: insb {{.*}}encoding: [0x6c]
# BYTES: outsb {{.*}}encoding: [0x6e]
