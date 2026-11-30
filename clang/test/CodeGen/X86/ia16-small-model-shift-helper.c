// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small \
// RUN:   -Oz -ffreestanding -fno-builtin -c %s -o %t.o
// RUN: llvm-readobj --relocations %t.o | FileCheck %s

typedef unsigned long uint32_t;
typedef unsigned short uint16_t;

uint32_t shift_right(uint32_t value, uint16_t count) {
  return value >> count;
}

// CHECK: Relocations [
// CHECK: R_386_PC16 __lshrsi3
