// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=tiny -std=c23 -O0 -I %S/../../lib/Headers -S -emit-llvm %s -o - | FileCheck %s --implicit-check-not=' asm '
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small -std=c23 -O2 -I %S/../../lib/Headers -S -emit-llvm %s -o - | FileCheck %s --implicit-check-not=' asm '
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=medium -std=c23 -O0 -I %S/../../lib/Headers -S -emit-llvm %s -o - | FileCheck %s --implicit-check-not=' asm '
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=compact -std=c23 -O2 -I %S/../../lib/Headers -S -emit-llvm %s -o - | FileCheck %s --implicit-check-not=' asm '
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=large -std=c23 -O0 -I %S/../../lib/Headers -S -emit-llvm %s -o - | FileCheck %s --implicit-check-not=' asm '
// RUN: %clang -target ia16-none-elf -march=80386 -mmemory-model=large -std=c23 -O2 -I %S/../../lib/Headers -S -emit-llvm %s -o - | FileCheck %s --implicit-check-not=' asm '
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=large -std=c23 -O2 -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --check-prefix=ASM --implicit-check-not=#APP
// RUN: %clang -target ia16-none-elf -march=80386 -mmemory-model=large -std=c23 -O2 -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --check-prefix=WIDE --implicit-check-not=#APP
#include <ia16intrin.h>

void call_on_stack(unsigned short ss, unsigned short sp,
                   const unsigned short __far *image,
                   ia16_regs_t __far *regs,
                   ia16_suspended_stack_t __far *suspended) {
  __ia16_intcall_on_stack(0x60, ss, sp, image, 12, regs, suspended);
}
unsigned short call_on_stack_ax(unsigned short ss, unsigned short sp,
                                const unsigned short __far *image,
                                const ia16_regs_t __far *regs,
                                ia16_suspended_stack_t __far *suspended) {
  return __ia16_intcall_on_stack_ax(0x60, ss, sp, image, 12, regs, suspended);
}
// CHECK-LABEL: define{{.*}} @call_on_stack(
// CHECK: alloca [30 x i16]{{.*}}addrspace(2)
// CHECK: call{{.*}} void @llvm.x86.ia16.firmware.foreign.stack(i16 {{.*}}, i8 0)
// CHECK-NOT: noreturn
// CHECK-LABEL: define{{.*}} @call_on_stack_ax(
// CHECK: alloca [25 x i16]{{.*}}addrspace(2)
// CHECK: call{{.*}} void @llvm.x86.ia16.firmware.foreign.stack(i16 {{.*}}, i8 1)
// CHECK: load i16, ptr addrspace(2)
// CHECK: ret i16

// ASM-LABEL: call_on_stack:
// ASM: movw %bx, %ss:52(%si)
// ASM: movw ${{.*}}, %ss:55(%si)
// ASM: movw %dx, %ss
// ASM-NEXT: movw %di, %sp
// ASM: iret
// ASM-LABEL: call_on_stack_ax:
// ASM: cld
// ASM-NEXT: movsw

// WIDE-LABEL: call_on_stack:
// WIDE: pushfw
// WIDE-NEXT: cli
// WIDE-NEXT: pushl %eax
// WIDE-NEXT: pushl %ebx
// WIDE-NEXT: pushl %ecx
// WIDE-NEXT: pushl %edx
// WIDE-NEXT: pushl %esi
// WIDE-NEXT: pushl %edi
// WIDE-NEXT: pushl %ebp
// WIDE: movw {{(%ss:)?}}12(%bp), %di
// WIDE: popl %ebp
// WIDE-NEXT: popl %edi
// WIDE-NEXT: popl %esi
// WIDE-NEXT: popl %edx
// WIDE-NEXT: popl %ecx
// WIDE-NEXT: popl %ebx
// WIDE-NEXT: popl %eax
// WIDE-LABEL: call_on_stack_ax:
// WIDE: cld
// WIDE-NEXT: movsw
