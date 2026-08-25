# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80386 -show-encoding %s 2>&1 | FileCheck --check-prefix=CHECK386 %s
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80486 -show-encoding %s 2>&1 | FileCheck --check-prefix=CHECK386 %s
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80586 -show-encoding --defsym PENTIUM=1 %s 2>&1 | FileCheck --check-prefix=CHECK586 %s

# CHECK386-NOT: not a recognized processor
# CHECK386-NOT: ignoring processor
# CHECK386: movl %eax, %ebx
# CHECK386: sete %al
# CHECK586-NOT: not a recognized processor
# CHECK586-NOT: ignoring processor
# CHECK586: movl %eax, %ebx
# CHECK586: sete %al
# CHECK586: cmpxchg8b (%bx)

.text
movl %eax, %ebx
sete %al
.ifdef PENTIUM
cmpxchg8b (%bx)
.endif
