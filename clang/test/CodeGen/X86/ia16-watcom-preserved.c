// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-pc-msdos -fwatcom-compat -O2 -S -mllvm -verify-machineinstrs %s -o - | FileCheck %s

// Watcom only permits parameter registers, return registers and the modify
// list to change. Multiplication implicitly modifies DX even for an i16 result.
#pragma aux bxmul parm [bx]
unsigned short bxmul(unsigned short a) { return a * a; }
// CHECK-LABEL: bxmul_:
// CHECK: pushw %dx
// CHECK: {{i?mulw}}
// CHECK: popw %dx
// CHECK: retw

#pragma aux dxmul parm routine [] value [dx]
unsigned short dxmul(unsigned short a, unsigned short b) { return a * b; }
// CHECK-LABEL: dxmul:
// CHECK: pushw %ax
// CHECK: {{i?mulw}}
// CHECK: movw %ax, %dx
// CHECK: popw %ax
// CHECK: retw $4

#pragma aux si_clobber parm routine [] modify [si]
void si_clobber(void) { __asm__ volatile("movw $0, %%si" ::: "si"); }
// CHECK-LABEL: si_clobber:
// CHECK-NOT: pushw %si
// CHECK: movw $0, %si
// CHECK-NOT: popw %si
// CHECK: retw
