// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-pc-msdos -march=8086 -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-pc-msdos -march=8086 -O0 -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-pc-msdos -march=8086 -O2 -mllvm -verify-machineinstrs -c %s -o %t.o

// Dynamic ES:DI inputs are used by newlib's DOS realpath and FCB syscalls.
// A constant zero masked the distinction from the generic x86 immediate e.
void dos_es_input(unsigned short segment, unsigned short offset) {
  __asm__ volatile("int $0x21" : : "a"((unsigned short)0x6000),
                   "e"(segment), "D"(offset) : "cc", "memory");
}

void dos_es_far_pointer(void __far *pointer) {
  __asm__ volatile("int $0x21" : : "a"((unsigned short)0x6000),
                   "e"(FP_SEG(pointer)), "D"(FP_OFF(pointer)) : "cc", "memory");
}

unsigned short dos_es_output(unsigned short segment) {
  unsigned short result;
  __asm__ volatile("movw %%ax, %0" : "=e"(result) : "a"(segment));
  return result;
}

// IR-LABEL: define{{.*}} @dos_es_input
// IR: asm sideeffect "int $$0x21", "{ax},{es},{di},
// IR-LABEL: define{{.*}} @dos_es_far_pointer
// IR: asm sideeffect "int $$0x21", "{ax},{es},{di},
// IR-LABEL: define{{.*}} @dos_es_output
// IR: asm sideeffect "movw %ax, $0", "={es},{ax},

// ASM-LABEL: dos_es_input:
// ASM: movw {{.*}}, %es
// ASM: int $33
// ASM-LABEL: dos_es_far_pointer:
// ASM: movw {{.*}}, %es
// ASM: int $33
// ASM-LABEL: dos_es_output:
// ASM: movw %ax, %es
