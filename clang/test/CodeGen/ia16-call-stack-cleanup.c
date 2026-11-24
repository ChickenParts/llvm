// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small \
// RUN:   -std=gnu23 -Oz -c %s -o %t-small.o
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=tiny \
// RUN:   -std=gnu23 -Oz -c %s -o %t-tiny.o
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=medium \
// RUN:   -std=gnu23 -Oz -c %s -o %t-medium.o
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=compact \
// RUN:   -std=gnu23 -Oz -c %s -o %t-compact.o
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=large \
// RUN:   -std=gnu23 -Oz -c %s -o %t-large.o
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small \
// RUN:   -std=gnu23 -Oz -S %s -o - | FileCheck %s --check-prefix=ASM

extern unsigned a, b;
extern void f(unsigned, unsigned, const char *, unsigned);

void g(const char *p, unsigned char n) {
  unsigned lo = a < b ? a : b;
  unsigned hi = a > b ? a : b;
  f(lo, hi - lo, p, n);
}

// ASM-LABEL: g:
// ASM: callw f
// ASM-NEXT: addw $8, %sp
