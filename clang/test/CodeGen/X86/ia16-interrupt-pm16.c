// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-pc-msdos -march=i386 -mmemory-model=tiny -std=gnu23 -ffreestanding -fno-stack-protector -O0 -S %s -o - | FileCheck %s
// RUN: %clang -target ia16-pc-msdos -march=i386 -mmemory-model=tiny -std=gnu23 -ffreestanding -fno-stack-protector -Oz -S %s -o - | FileCheck %s

#include <ia16intrin.h>

[[gnu::interrupt]] __attribute__((noinline, used))
void pm16_nmi(ia16_interrupt_frame_ptr_t) {}

// This ordinary, no-data interrupt handler needs no DS setup: its complete
// body is stack-only and returns through the 16-bit interrupt frame.
// CHECK-LABEL: pm16_nmi:
// CHECK-NOT: call
// CHECK-NOT: %ds:
// CHECK-NOT: movw {{.*}}, %ds
// CHECK: iretw
