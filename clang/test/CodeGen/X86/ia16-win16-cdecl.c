// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-pc-windows-elf -mmemory-model=tiny -O1 -S %s -o - | FileCheck %s --check-prefix=WIN
// RUN: %clang -target ia16-pc-windows-elf -mmemory-model=small -O1 -S %s -o - | FileCheck %s --check-prefix=WIN
// RUN: %clang -target ia16-pc-windows-elf -mmemory-model=compact -O1 -S %s -o - | FileCheck %s --check-prefix=WIN
// RUN: %clang -target ia16-pc-windows-elf -mmemory-model=medium -O1 -S %s -o - | FileCheck %s --check-prefix=WIN
// RUN: %clang -target ia16-pc-windows-elf -mmemory-model=large -O1 -S %s -o - | FileCheck %s --check-prefix=WIN
// RUN: %clang -target ia16-none-elf -mmemory-model=small -O1 -S %s -o - | FileCheck %s --check-prefix=GNU
// RUN: %clang -target ia16-pc-windows-elf -mmemory-model=small -c %s -o %t.o
// RUN: llvm-readobj --file-headers %t.o | FileCheck %s --check-prefix=ELF
extern void foreign(void);
extern int global;
int test(int __attribute__((address_space(3))) *p) {
  int x = *p;
  foreign();
  return x + global;
}
void store_far(int __attribute__((address_space(3))) *p, int value) {
  *p = value;
}
void clobber(void) { __asm__ volatile ("movw $1, %%bx" ::: "bx", "si", "di"); }
// WIN-LABEL: test:
// WIN-NOT: %ds
// WIN: %es:
// WIN-NOT: %ds
// WIN: call
// WIN-NOT: %ds
// WIN: ret
// WIN-LABEL: store_far:
// WIN-NOT: %ds
// WIN: %es:
// WIN-NOT: %ds
// WIN: ret
// WIN-LABEL: clobber:
// WIN-NOT: pushw %bx
// WIN: pushw %di
// WIN: pushw %si
// WIN: movw $1, %bx
// WIN: popw %si
// WIN: popw %di
// WIN-NOT: popw %bx
// WIN: ret
// GNU-LABEL: clobber:
// GNU: pushw %bx
// GNU: popw %bx
// ELF: Format: elf32-i386
