// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=tiny -Oz -S %s -o - | FileCheck %s
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -Oz -S %s -o - | FileCheck %s
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=medium -Oz -S %s -o - | FileCheck %s
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=compact -Oz -S %s -o - | FileCheck %s
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=large -Oz -S %s -o - | FileCheck %s
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -O0 -emit-llvm -S %s -o - | FileCheck %s --check-prefix=IR
// Match newlib's sys/cdefs.h definition; consumers may include it first.
#define __packed __attribute__((__packed__))
#include <ia16intrin.h>
[[clang::ia16_far]] unsigned short __watcall target(unsigned short value) {
  return value + 3;
}
unsigned short invoke(unsigned short segment, unsigned short bottom,
                      unsigned short top) {
  return __ia16_call_on_stack(segment, bottom, top, target, 42);
}
// CHECK-LABEL: invoke:
// CHECK: pushfw
// CHECK-NEXT: cli
// CHECK: pushw %ss:(%si)
// CHECK: movw %ss, %si
// CHECK-NEXT: movw %sp, %di
// CHECK-NEXT: movw %si, %es
// CHECK: cmpw %es:4(%di), %dx
// CHECK: cmpw %cx, %dx
// CHECK: movw %cx, %ss
// CHECK-NEXT: movw %dx, %sp
// CHECK: pushw %es:2(%di)
// CHECK: pushw %es:(%di)
// CHECK: popfw
// IR-LABEL: define{{.*}} @invoke
// IR-NOT: asm sideeffect
// IR: call{{.*}} i16 @llvm.x86.ia16.call.on.stack(ptr addrspace(2) {{.*}}, i16 {{.*}})
// IR-NOT: asm sideeffect
// CHECK-NEXT: cld
// CHECK-NEXT: lcallw *%ss:(%si)
// CHECK-NEXT: cli
// CHECK: movw %si, %ss
// CHECK-NEXT: movw %di, %sp
// CHECK: popfw
