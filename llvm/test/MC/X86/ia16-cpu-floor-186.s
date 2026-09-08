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
