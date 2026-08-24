# RUN: not llvm-mc -triple ia16-none-elf -mcpu=80286 -filetype=null %s 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: llvm-mc -triple ia16-none-elf -mcpu=i386 -filetype=obj %s -o /dev/null
# RUN: llvm-mc -triple ia16-none-elf -mcpu=80386 -filetype=obj %s -o /dev/null

# ERR-COUNT-12: error: instruction requires: 80386 or later

movl %eax, %ebx
pushl %eax
shldw $1, %ax, %bx
movzwl %ax, %eax
bsfw %ax, %bx
movzbw %al, %bx
pushw %fs
movw %ax, %gs
jecxz .Ldone
insl
outsl
rsm
.Ldone:
