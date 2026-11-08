// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=tiny -Oz -fwatcom-compat -S -o - %s | FileCheck %s --implicit-check-not=adc --implicit-check-not=sbb
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -Oz -fwatcom-compat -S -o - %s | FileCheck %s --implicit-check-not=adc --implicit-check-not=sbb
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=medium -Oz -fwatcom-compat -S -o - %s | FileCheck %s --implicit-check-not=adc --implicit-check-not=sbb
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=compact -Oz -fwatcom-compat -S -o - %s | FileCheck %s --implicit-check-not=adc --implicit-check-not=sbb
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=large -Oz -fwatcom-compat -S -o - %s | FileCheck %s --implicit-check-not=adc --implicit-check-not=sbb

typedef unsigned char uint8_t;
typedef unsigned int uint16_t;

// These exercise the target's segmented offset arithmetic; C object bounds
// still apply to pointer arithmetic and dereferences.
// CHECK-LABEL: at_0x20:
// CHECK: addw $32, %bx
// CHECK: movw {{.*}}, %es
// CHECK: movb %es:(%bx), %al
uint8_t at_0x20(const uint8_t __far *p) { return p[0x20]; }

// CHECK-LABEL: at_i:
// CHECK: addw {{.*}}, %bx
// CHECK: movw {{.*}}, %es
// CHECK: movb %es:(%bx), %al
uint8_t at_i(const uint8_t __far *p, uint16_t i) { return p[i]; }

// CHECK-LABEL: advance:
// CHECK: movw {{.*}}, %dx
// CHECK: addw {{.*}}, %ax
const uint8_t __far *advance(const uint8_t __far *p, uint16_t n) { return p + n; }

// CHECK-LABEL: first_mcb:
// CHECK: addw $-2, %bx
// CHECK: movw {{.*}}, %es
// CHECK: movw %es:(%bx), %ax
uint16_t first_mcb(const uint16_t __far *lol) { return lol[-1]; }
