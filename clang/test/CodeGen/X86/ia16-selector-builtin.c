// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small \
// RUN:   -std=gnu23 -ffreestanding -fno-builtin -O2 -S -emit-llvm %s -o - \
// RUN:   | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small \
// RUN:   -std=gnu23 -ffreestanding -fno-builtin -O2 -mllvm -verify-machineinstrs \
// RUN:   -c %s -o %t.o
// RUN: %clang -target i386-none-elf -std=gnu23 -ffreestanding -fno-builtin \
// RUN:   -O2 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR-I386
// RUN: %clang -target x86_64-none-elf -std=gnu23 -ffreestanding -fno-builtin \
// RUN:   -O2 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR-X86-64

// GCC's __segment result is a distinct type in protected mode.  Clang does
// not implement IA-16 protected mode yet, so the real-mode lowering is an
// identity in the 16-bit scalar ABI.  On wider X86 targets the declared
// unsigned short result requires an explicit truncation from unsigned int.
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

// IR-I386-LABEL: define{{.*}} i16 @ia16_selector(i32
// IR-I386:       trunc i32 {{.*}} to i16
// IR-I386:       ret i16
// IR-X86-64-LABEL: define{{.*}} i16 @ia16_selector(i32
// IR-X86-64:       trunc i32 {{.*}} to i16
// IR-X86-64:       ret i16
