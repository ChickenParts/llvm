// RUN: split-file %s %t
// RUN: %clang -target ia16-none-elf -mcpu=pentium -ffreestanding -O2 \
// RUN:   -S %t/pentium.c -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-none-elf -mcpu=pentium -ffreestanding -O2 \
// RUN:   -c %t/pentium.c -o %t.pentium.o
// RUN: llvm-objdump -d %t.pentium.o | FileCheck %s --check-prefix=OBJECT
// RUN: %clang -target ia16-none-elf -mcpu=8086 -ffreestanding -O2 \
// RUN:   -c %t/local-target.c -o %t.local.o
// RUN: llvm-objdump -d %t.local.o | FileCheck %s --check-prefix=LOCAL
// RUN: %clang -target ia16-none-elf -mcpu=8086 -ffreestanding \
// RUN:   -fsyntax-only %t/include-only.c

// The public IA-16 scalar intrinsics use explicit architectural 32-bit
// registers only inside their inline-assembly bridge.  Ordinary C values stay
// in memory or in the established split-i32/split-i64 ABI.

// ASM-LABEL: read_tsc:
// ASM: rdtsc
// ASM: movl %eax,
// ASM: movl %edx,
// ASM-NOT: call
// ASM-LABEL: read_msr:
// ASM: rdmsr
// ASM-LABEL: write_msr:
// ASM: wrmsr
// ASM-LABEL: read_cr4:
// ASM: movl %cr4, %eax
// ASM-LABEL: write_cr4:
// ASM: movl %eax, %cr4
// ASM-LABEL: read_cpuid:
// ASM: cpuid
// ASM-LABEL: read_cpuid_subleaf:
// ASM: cpuid

// OBJECT: rdtsc
// OBJECT: rdmsr
// OBJECT: wrmsr
// OBJECT: movl %cr4, %eax
// OBJECT: movl %eax, %cr4
// OBJECT: cpuid

// A translation unit may remain at the 8086 floor while explicitly marked
// functions opt in to the required generation.
// LOCAL: rdtsc
// LOCAL: rdmsr
// LOCAL: wrmsr
// LOCAL: cpuid

//--- pentium.c
#include <x86intrin.h>

unsigned long long read_tsc(void) { return __rdtsc(); }

unsigned long long read_msr(unsigned long reg) { return __readmsr(reg); }

void write_msr(unsigned long reg, unsigned long long value) {
  __writemsr(reg, value);
}

unsigned long read_cr4(void) { return __readcr4(); }

void write_cr4(unsigned long value) { __writecr4(value); }

void read_cpuid(unsigned long registers[4], unsigned long leaf) {
  __cpuid(registers, leaf);
}

void read_cpuid_subleaf(unsigned long registers[4], unsigned long leaf,
                        unsigned long subleaf) {
  __cpuidex(registers, leaf, subleaf);
}

//--- local-target.c
#include <x86intrin.h>

__attribute__((target("arch=pentium")))
unsigned long long local_read_tsc(void) {
  return __rdtsc();
}

__attribute__((target("arch=pentium")))
unsigned long long local_read_msr(unsigned long reg) {
  return __readmsr(reg);
}

__attribute__((target("arch=pentium")))
void local_write_msr(unsigned long reg, unsigned long long value) {
  __writemsr(reg, value);
}

__attribute__((target("arch=i486")))
void local_cpuid(unsigned long registers[4], unsigned long leaf) {
  __cpuid(registers, leaf);
}

//--- include-only.c
#include <x86intrin.h>

unsigned short scalar_identity(unsigned short value) { return value; }
