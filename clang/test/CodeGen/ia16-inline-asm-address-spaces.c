// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=small -O2 -S %s -o - | FileCheck %s --check-prefix=STACK
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=compact -O0 -S %s -o /dev/null
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=large -O2 -S %s -o /dev/null
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=small -O2 -DEXPLICIT_FAR -S %s -o /dev/null

unsigned short global;

void write_global(void) { __asm__ volatile("movw %%cs, %0" : "=m"(global)); }
unsigned short read_global(void) {
  unsigned short x;
  __asm__ volatile("movw %1, %0" : "=r"(x) : "m"(global));
  return x;
}
void increment_global(void) { __asm__ volatile("incw %0" : "+m"(global)); }
void write_local(void) {
  unsigned short x;
  __asm__ volatile("movw %%cs, %0" : "=m"(x));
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
#endif

unsigned short read_cs_data(
    unsigned short __attribute__((address_space(7))) *p) {
  unsigned short x;
  // STACK-LABEL: read_cs_data:
  // STACK: movw %cs:({{%[a-z]+}}),
  __asm__ volatile("movw %1, %0" : "=r"(x) : "m"(*p));
  return x;
}
