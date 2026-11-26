// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=tiny -O0 -I %S/../../lib/Headers -S -emit-llvm %s -o - | FileCheck %s
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small -O2 -I %S/../../lib/Headers -S -emit-llvm %s -o - | FileCheck %s
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=medium -O0 -I %S/../../lib/Headers -S -emit-llvm %s -o - | FileCheck %s
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=compact -O2 -I %S/../../lib/Headers -S -emit-llvm %s -o - | FileCheck %s
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=large -O0 -I %S/../../lib/Headers -S -emit-llvm %s -o - | FileCheck %s
// RUN: %clang -target ia16-none-elf -march=80386 -mmemory-model=large -O2 -I %S/../../lib/Headers -S -emit-llvm %s -o - | FileCheck %s --check-prefix=WIDE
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
// CHECK-LABEL: define{{.*}} @call_on_stack
// CHECK: alloca [30 x i16]{{.*}}addrspace(2)
// CHECK: call {{.*}}void asm sideeffect
// CHECK-SAME: movw %bx, %ss:52(%si)
// CHECK-SAME: movw $$1f, %ss:55(%si)
// CHECK-SAME: movw %dx, %ss
// CHECK-SAME: movw %di, %sp
// CHECK-SAME: iret
// CHECK-SAME: ~{memory}
// CHECK-NOT: noreturn
// WIDE: call {{.*}}void asm sideeffect "pushfw{{.*}}pushl %eax{{.*}}pushl %ebx{{.*}}pushl %ecx{{.*}}pushl %edx{{.*}}pushl %esi{{.*}}pushl %edi{{.*}}pushl %ebp
// WIDE-SAME: movw %ss:12(%bp), %di
// WIDE-SAME: popl %ebp{{.*}}popl %edi{{.*}}popl %esi{{.*}}popl %edx{{.*}}popl %ecx{{.*}}popl %ebx{{.*}}popl %eax
// CHECK-LABEL: define{{.*}} @call_on_stack_ax
// CHECK: alloca [25 x i16]{{.*}}addrspace(2)
// CHECK: call {{.*}}void asm sideeffect
// CHECK-SAME: cld\0A\09movsw
// CHECK-NOT: rep movsw
// CHECK: load i16, ptr addrspace(2)
// CHECK: ret i16
// WIDE-LABEL: define{{.*}} @call_on_stack_ax
// WIDE: alloca [25 x i16]{{.*}}addrspace(2)
// WIDE: call {{.*}}void asm sideeffect
// WIDE-SAME: cld\0A\09movsw
// WIDE-NOT: rep movsw
// WIDE: load i16, ptr addrspace(2)
// WIDE: ret i16
