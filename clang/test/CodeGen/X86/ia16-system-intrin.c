// REQUIRES: x86-registered-target
// RUN: split-file %s %t
// RUN: %clang -target ia16-none-elf -mcpu=80586 -E -dM %t/include-only.c | FileCheck %s --check-prefix=PENTIUM-MACRO
// RUN: %clang -target ia16-none-elf -mcpu=pentium_mmx -E -dM %t/include-only.c | FileCheck %s --check-prefix=PMMX-MACRO
// RUN: %clang -target ia16-none-elf -mcpu=pentium -O2 -S %t/pentium.c -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-none-elf -mcpu=pentium -O2 -c %t/pentium.c -o %t.o
// RUN: llvm-objdump -d %t.o | FileCheck %s --check-prefix=OBJECT
// RUN: %clang -target ia16-none-elf -mcpu=8086 -O2 -S %t/local-target.c -o - | FileCheck %s --check-prefix=LOCAL
// RUN: not %clang -target ia16-none-elf -mcpu=80486 -c %t/rdtsc-486.c -o %t.bad.o 2>&1 | FileCheck %s --check-prefix=NEEDS586
// RUN: not %clang -target ia16-none-elf -mcpu=80486 -c %t/cmpxchg8b-486.c -o %t.bad-cx8.o 2>&1 | FileCheck %s --check-prefix=NEEDSCX8
// RUN: not %clang -target ia16-none-elf -mcpu=pentium -c %t/mmx-pentium.c -o %t.bad.o 2>&1 | FileCheck %s --check-prefix=NEEDSPMMX

// PENTIUM-MACRO: #define __i586__ 1
// PENTIUM-MACRO: #define __pentium__ 1
// PMMX-MACRO: #define __MMX__ 1
// PMMX-MACRO: #define __pentium_mmx__ 1

// ASM-LABEL: cpuid_leaf:
// ASM: cpuid
// ASM-LABEL: cpuid_subleaf:
// ASM: cpuid
// ASM-LABEL: read_tsc:
// ASM: rdtsc
// ASM-LABEL: read_msr:
// ASM: rdmsr
// ASM-LABEL: write_msr:
// ASM: wrmsr
// ASM-LABEL: read_cr4:
// ASM: movl %cr4, %eax
// ASM-LABEL: write_cr4:
// ASM: movl %eax, %cr4
// ASM-LABEL: compare_exchange_qword:
// ASM-NOT: call
// ASM: lock{{.*}}cmpxchg8b
// ASM: set{{e|z}}
// ASM-NOT: call

// OBJECT: cpuid
// OBJECT: rdtsc
// OBJECT: rdmsr
// OBJECT: wrmsr
// OBJECT: movl %cr4, %eax
// OBJECT: movl %eax, %cr4
// OBJECT: lock{{.*}}cmpxchg8b
// OBJECT: set{{e|z}}

// LOCAL: rdtsc
// LOCAL: movl %cr4, %eax
// LOCAL-LABEL: local_compare_exchange_qword:
// LOCAL-NOT: call
// LOCAL: lock{{.*}}cmpxchg8b
// LOCAL: set{{e|z}}
// LOCAL-NOT: call

// NEEDS586: error: instruction requires: Pentium
// NEEDSCX8: error: instruction requires:
// NEEDSPMMX: error: instruction requires: Pentium MMX

//--- include-only.c
#include <x86intrin.h>

//--- pentium.c
#include <x86intrin.h>

void cpuid_leaf(unsigned int leaf, unsigned int *a, unsigned int *b,
                unsigned int *c, unsigned int *d) {
  __ia16_cpuid(leaf, a, b, c, d);
}

void cpuid_subleaf(unsigned int leaf, unsigned int subleaf, unsigned int *a,
                   unsigned int *b, unsigned int *c, unsigned int *d) {
  __ia16_cpuid_count(leaf, subleaf, a, b, c, d);
}

unsigned long long read_tsc(void) { return __ia16_rdtsc(); }

unsigned long long read_msr(unsigned int index) { return __ia16_rdmsr(index); }

void write_msr(unsigned int index, unsigned long long value) {
  __ia16_wrmsr(index, value);
}

unsigned int read_cr4(void) { return __ia16_read_cr4(); }

void write_cr4(unsigned int value) { __ia16_write_cr4(value); }

unsigned char compare_exchange_qword(volatile unsigned long long *address,
                                     unsigned long long *expected,
                                     unsigned long long desired) {
  return __ia16_cmpxchg8b(address, expected, desired);
}

//--- local-target.c
#include <x86intrin.h>

__attribute__((target("arch=pentium")))
unsigned long long local_tsc(void) {
  return __ia16_rdtsc();
}

__attribute__((target("arch=pentium")))
unsigned int local_cr4(void) {
  return __ia16_read_cr4();
}

__attribute__((target("arch=pentium")))
unsigned char
local_compare_exchange_qword(volatile unsigned long long *address,
                             unsigned long long *expected,
                             unsigned long long desired) {
  return __ia16_cmpxchg8b(address, expected, desired);
}

//--- rdtsc-486.c
void reject_rdtsc(void) { __asm__ volatile("rdtsc"); }

//--- cmpxchg8b-486.c
void reject_cmpxchg8b(volatile unsigned long long *address) {
  __asm__ volatile("cmpxchg8b %0"
                   : "+m"(*address)
                   :
                   : "eax", "ebx", "ecx", "edx", "cc", "memory");
}

//--- mmx-pentium.c
void reject_mmx(void) { __asm__ volatile("paddw %mm0, %mm1"); }
