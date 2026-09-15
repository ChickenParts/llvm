// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-pc-msdos -march=8086 -Os -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s
// RUN: %clang -target ia16-pc-msdos -march=8086 -Os -c %s -o %t.o

// Near-to-far conversion supplies DS. Register coalescing can make the
// ES constraint a direct segment-to-segment COPY after allocation.
void set_extra_segment(char *pointer) {
  __asm__ volatile("" : : "e"(FP_SEG(pointer)));
}
// CHECK-LABEL: set_extra_segment:
// CHECK: pushw %ds
// CHECK-NEXT: popw %es
