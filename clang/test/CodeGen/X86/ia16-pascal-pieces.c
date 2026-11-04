// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-pc-msdos -mmemory-model=tiny -S -O1 %s -o - | FileCheck %s --check-prefixes=COMMON,NEAR
// RUN: %clang --target=ia16-pc-msdos -mmemory-model=small -S -O1 %s -o - | FileCheck %s --check-prefixes=COMMON,NEAR
// RUN: %clang --target=ia16-pc-msdos -mmemory-model=compact -S -O1 %s -o - | FileCheck %s --check-prefixes=COMMON,NEAR
// RUN: %clang --target=ia16-pc-msdos -mmemory-model=medium -S -O1 %s -o - | FileCheck %s --check-prefixes=COMMON,FAR
// RUN: %clang --target=ia16-pc-msdos -mmemory-model=large -S -O1 %s -o - | FileCheck %s --check-prefixes=COMMON,FAR

typedef const char __far *farptr;
typedef void (__pascal *fn)(unsigned, farptr, farptr, unsigned);
extern void __pascal target(unsigned, farptr, farptr, unsigned);

// Each pointer is pushed segment first, leaving its offset at the lower address.
// COMMON-LABEL: direct:
// COMMON: movw $1, %ax
// COMMON: pushw %ax
// COMMON: movw $4386, %ax
// COMMON: pushw %ax
// COMMON: movw $13124, %ax
// COMMON: pushw %ax
// COMMON: movw $21862, %ax
// COMMON: pushw %ax
// COMMON: movw $30600, %ax
// COMMON: pushw %ax
// COMMON: movw $2, %ax
// COMMON: pushw %ax
// NEAR: callw target
// FAR: lcallw {{.*}}target
void direct(void) {
  target(1, (farptr)0x11223344UL, (farptr)0x55667788UL, 2);
}

// COMMON-LABEL: indirect:
// NEAR: movw $4386, %ax
// NEAR: pushw %ax
// NEAR: movw $13124, %ax
// NEAR: pushw %ax
// NEAR: movw $21862, %ax
// NEAR: pushw %ax
// NEAR: movw $30600, %ax
// NEAR: pushw %ax
// NEAR: callw *
// FAR: movw $21862, %ss:4(%bx)
// FAR: movw $30600, %ss:2(%bx)
// FAR: movw $4386, %ss:8(%bx)
// FAR: movw $13124, %ss:6(%bx)
// FAR: lcallw *
void indirect(fn f) {
  f(1, (farptr)0x11223344UL, (farptr)0x55667788UL, 2);
}

// COMMON-LABEL: callee:
// NEAR: movw 6(%bp), %ax
// NEAR: retw $8
// FAR: movw 8(%bp), %ax
// FAR: lretw $8
unsigned __pascal callee(unsigned a, farptr p, unsigned b) {
  return (unsigned long)p;
}
