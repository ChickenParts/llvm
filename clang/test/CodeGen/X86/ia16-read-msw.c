// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-none-elf -march=80286 -mmemory-model=tiny -std=c23 -ffreestanding -O2 -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang --target=ia16-none-elf -march=i386 -mmemory-model=large -std=c23 -ffreestanding -Oz -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR --implicit-check-not=' asm '

#include <ia16intrin.h>

unsigned short read_msw(void) {
  return __ia16_read_msw();
}

// ASM-LABEL: read_msw:
// ASM: {{smsww?}} %ax
// ASM: retw
// IR-LABEL: define{{.*}} @read_msw(
// IR: call addrspace(1) i16 @llvm.x86.ia16.read.msw()
// IR-NEXT: ret i16
