// REQUIRES: vax-registered-target
// RUN: %clang -target vax-unknown-none-elf -O0 -S -o %t.O0.s %s
// RUN: FileCheck %s --check-prefix=O0 < %t.O0.s
// RUN: %clang -target vax-unknown-none-elf -O0 -c -o %t.O0.o %s
// RUN: %clang -target vax-unknown-none-elf -O2 -S -o %t.O2.s %s
// RUN: FileCheck %s --check-prefix=O2 < %t.O2.s
// RUN: %clang -target vax-unknown-none-elf -O2 -c -o %t.O2.o %s

// Keep these wrappers in sync with Rooster's arch/vax/mtpr.h. The generic g
// constraints allow the backend to pass spilled values through memory.
static inline void mtpr(int value, int reg) {
  __asm__ volatile("mtpr %0, %1" : : "g"(value), "g"(reg) : "memory");
}

static inline int mfpr(int reg) {
  int value;
  __asm__ volatile("mfpr %1, %0" : "=g"(value) : "g"(reg));
  return value;
}

void paging_probe(int p0br, int p0lr) {
  mtpr(p0br, 8);
  mtpr(p0lr, 9);
  mtpr(0, 57);
}

int mfpr_probe(int reg) { return mfpr(reg); }

// O0-LABEL: mtpr:
// O0: mtpr ({{%[a-z0-9]+}}), ({{%[a-z0-9]+}})
// O0-LABEL: mfpr:
// O0: mfpr ({{%[a-z0-9]+}}), ({{%[a-z0-9]+}})

// O2: mtpr
// O2: mfpr
