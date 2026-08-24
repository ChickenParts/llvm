# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80386 -show-encoding %s 2>&1 | FileCheck --check-prefix=CHECK %s
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80486 -show-encoding %s 2>&1 | FileCheck --check-prefix=CHECK %s

# CHECK-NOT: not a recognized processor
# CHECK-NOT: ignoring processor
# CHECK: movl %eax, %ebx
# CHECK: sete %al

.text
movl %eax, %ebx
sete %al
