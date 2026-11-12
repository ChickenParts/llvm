// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=small -O2 -S %s -o - | FileCheck %s --check-prefix=STACK
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=tiny -O0 -S %s -o - | FileCheck %s --check-prefix=STACK0
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=compact -O0 -S %s -o /dev/null
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=large -O2 -S %s -o /dev/null
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=small -O2 -DEXPLICIT_FAR -S %s -o /dev/null
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=compact -O2 -S %s -o - | FileCheck %s --check-prefix=FAR
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=tiny -O0 -DEXPLICIT_FAR -S %s -o /dev/null
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=small -O0 -DEXPLICIT_FAR -S %s -o /dev/null
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=medium -O2 -DEXPLICIT_FAR -S %s -o /dev/null
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=compact -O2 -DEXPLICIT_FAR -mllvm -verify-machineinstrs -c %s -o %t.o
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=large -O0 -DEXPLICIT_FAR -c %s -o %t.o

unsigned short global;

// FAR-LABEL: write_global:
// FAR: movw $global-"global!", [[OFFSET:%[a-z]+]]
// FAR: movw $"global!"@SEG16, [[SEG:%[a-z]+]]
// FAR: movw [[SEG]], %es
// FAR: movw %cs, %es:([[OFFSET]])
void write_global(void) { __asm__ volatile("movw %%cs, %0" : "=m"(global)); }
unsigned short read_global(void) {
  unsigned short x;
  __asm__ volatile("movw %1, %0" : "=r"(x) : "m"(global));
  return x;
}
void increment_global(void) { __asm__ volatile("incw %0" : "+m"(global)); }
void write_offsettable(void) {
  __asm__ volatile("movw %%cs, %0" : "=o"(global));
}
void branch_on_global(void) {
  __asm__ goto("cmpw $0, %0; je %l[done]" : : "m"(global) : "cc" : done);
done:
  return;
}
void write_local(void) {
  unsigned short x;
  __asm__ volatile("movw %%cs, %0" : "=m"(x));
}

void mixed_global_and_local(void) {
  unsigned short x;
  __asm__ volatile("movw %1, %%ax; movw %%ax, %0"
                   : "=m"(x) : "m"(global) : "ax");
  __asm__ volatile("" : : "m"(x));
}

// STACK0-LABEL: write_local_live:
// STACK0: movw $9320, %ss:
unsigned short write_local_live(void) {
  unsigned short x;
  __asm__ volatile("movw %1, %0" : "=r"(x) : "m"(global));
  __asm__ volatile("movw $0x2468, %0" : "=m"(x));
  return x;
}

void write_stack(unsigned short __attribute__((address_space(2))) *p) {
  // STACK-LABEL: write_stack:
  // STACK: movw %cs, %ss:({{%[a-z]+}})
  __asm__ volatile("movw %%cs, %0" : "=m"(*p));
}

#ifdef EXPLICIT_FAR
void write_far(unsigned short __attribute__((address_space(3))) *p) {
  __asm__ volatile("movw %%cs, %0" : "=m"(*p));
}
unsigned short read_far(unsigned short __attribute__((address_space(3))) *p) {
  unsigned short x;
  __asm__ volatile("movw %1, %0" : "=r"(x) : "m"(*p));
  return x;
}
void write_far_index(unsigned short __attribute__((address_space(3))) *p) {
  __asm__ volatile("movw %%cs, %0" : "=m"(p[3]));
}
void same_far_segment(unsigned short __attribute__((address_space(3))) *p) {
  __asm__ volatile("movw %1, %%ax; addw %%ax, %0"
                   : "+m"(*p) : "m"(p[3]) : "ax", "cc");
}
#endif

unsigned short read_cs_data(
    unsigned short __attribute__((address_space(7))) *p) {
  unsigned short x;
  // STACK-LABEL: read_cs_data:
  // STACK: movw %cs:({{%[a-z]+}}),
  __asm__ volatile("movw %1, %0" : "=r"(x) : "m"(*p));
  return x;
}

void write_huge_stack(unsigned short __attribute__((address_space(2))) *p) {
  unsigned short __attribute__((address_space(4))) *q =
      (unsigned short __attribute__((address_space(4))) *)p;
  __asm__ volatile("movw %%cs, %0" : "=m"(*q));
}
