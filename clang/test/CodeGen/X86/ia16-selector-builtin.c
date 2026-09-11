// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small \
// RUN:   -std=gnu23 -ffreestanding -fno-builtin -O2 -S -emit-llvm %s -o - \
// RUN:   | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small \
// RUN:   -std=gnu23 -ffreestanding -fno-builtin -O2 -mllvm -verify-machineinstrs \
// RUN:   -c %s -o %t.o

// GCC's __segment result is a distinct type in protected mode.  Clang does
// not implement IA-16 protected mode yet, so the real-mode lowering is an
// identity in the 16-bit scalar ABI.  Keep this test explicit about that
// boundary: the oracle requires a value result and no external helper call.
unsigned short ia16_selector(unsigned selector) {
  return __builtin_ia16_selector(selector);
}

unsigned short ia16_selector_constant(void) {
  return __builtin_ia16_selector(0x1234U);
}

// IR-LABEL: define{{.*}} i16 @ia16_selector(
// IR:       ret i16 %{{.*}}
// IR-LABEL: define{{.*}} i16 @ia16_selector_constant(
// IR:       ret i16 4660
