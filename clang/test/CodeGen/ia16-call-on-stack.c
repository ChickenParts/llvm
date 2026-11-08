// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=tiny -Oz -S %s -o - | FileCheck %s
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -Oz -S %s -o - | FileCheck %s
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=medium -Oz -S %s -o - | FileCheck %s
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=compact -Oz -S %s -o - | FileCheck %s
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=large -Oz -S %s -o - | FileCheck %s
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
// CHECK: movw %ss, %si
// CHECK: movw %si, %es
// CHECK: movw %di, %bx
// CHECK-NEXT: addw $18, %bx
// CHECK-NEXT: cmpw %es:4(%di), %bx
// CHECK: movw %dx, %ss
// CHECK-NEXT: movw %cx, %sp
// CHECK: pushw %es:2(%di)
// CHECK: pushw %es:(%di)
// CHECK: popfw
// CHECK-NEXT: cld
// CHECK-NEXT: lcallw *%ss:(%si)
// CHECK-NEXT: cli
// CHECK: movw %si, %ss
// CHECK-NEXT: movw %di, %sp
// CHECK: popfw
