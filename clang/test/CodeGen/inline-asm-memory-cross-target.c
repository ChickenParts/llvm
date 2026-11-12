// REQUIRES: x86-registered-target, arm-registered-target, m68k-registered-target
// RUN: %clang --target=x86_64-none-elf -O2 -S %s -o /dev/null
// RUN: %clang --target=armv7-none-eabi -O2 -S %s -o /dev/null
// RUN: %clang --target=m68k-none-elf -O2 -S %s -o /dev/null

int memory;
int read_memory(void) {
  int value;
  __asm__ volatile("" : "=r"(value) : "m"(memory));
  return value;
}
