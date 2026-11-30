// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=i386 -mmemory-model=tiny -O2 -I %S/../../../lib/Headers -S %s -o - | FileCheck %s
// RUN: %clang -target ia16-none-elf -march=i386 -mmemory-model=small -O2 -I %S/../../../lib/Headers -S %s -o - | FileCheck %s
// RUN: %clang -target ia16-none-elf -march=i386 -mmemory-model=medium -O2 -I %S/../../../lib/Headers -S %s -o - | FileCheck %s
// RUN: %clang -target ia16-none-elf -march=i386 -mmemory-model=compact -O2 -I %S/../../../lib/Headers -S %s -o - | FileCheck %s
// RUN: %clang -target ia16-none-elf -march=i386 -mmemory-model=large -O2 -I %S/../../../lib/Headers -S %s -o - | FileCheck %s

#include <ia16intrin.h>

unsigned short read_task(void) { return __ia16_sldt(); }
void write_task(unsigned short selector) { __ia16_lldt(selector); }

// CHECK-LABEL: read_task:
// CHECK: sldt
// CHECK-LABEL: write_task:
// CHECK: lldt
