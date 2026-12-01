// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=i386 -mmemory-model=tiny -I %S/../../../lib/Headers -O2 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-none-elf -march=i386 -mmemory-model=small -I %S/../../../lib/Headers -O2 -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --check-prefix=ASM

#include <ia16intrin.h>

_Static_assert(sizeof(ia16_realmode_context32_t) == 46, "real-mode context size");

[[noreturn]] void resume(ia16_realmode_context32_t context) {
  ia16_realmode_context_transfer32(context);
}

// IR-LABEL: define{{.*}} @resume(
// IR: alloca [23 x i16]{{.*}}addrspace(2)
// IR: call addrspace(1) void @llvm.x86.ia16.realmode.context.transfer32
// IR-NEXT: unreachable
// ASM-LABEL: resume:
// ASM: movw %ss:44(%si), %dx
// ASM-NEXT: movw %ss:42(%si), %di
// ASM: subw $42, %di
// ASM: movl %eax, %es:{{.*}}(%di)
// ASM: movw %ax, %es:40(%di)
// ASM-NEXT: movw %dx, %ss
// ASM-NEXT: movzwl %di, %esp
// ASM: popl %ebp
// ASM: popw %gs
// ASM-NEXT: iretw
