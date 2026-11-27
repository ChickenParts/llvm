// REQUIRES: x86-registered-target
// RUN: split-file %s %t
// RUN: %clang -target ia16-none-elf -march=80586 -E -dM %t/include-only.c | FileCheck %s --check-prefix=PENTIUM-MACRO
// RUN: %clang -target ia16-none-elf -march=pentium_mmx -E -dM %t/include-only.c | FileCheck %s --check-prefix=PMMX-MACRO
// RUN: %clang -target ia16-none-elf -march=pentium -Werror=incompatible-pointer-types -O0 -S -emit-llvm %t/pentium.c -o - | FileCheck %s --check-prefix=IR --implicit-check-not="asm sideeffect"
// RUN: %clang -target ia16-none-elf -march=pentium -Werror=incompatible-pointer-types -O2 -mllvm -verify-machineinstrs -S %t/pentium.c -o - | FileCheck %s --check-prefix=ASM --implicit-check-not="#APP"
// RUN: %clang -target ia16-none-elf -march=pentium -Werror=incompatible-pointer-types -O2 -mllvm -verify-machineinstrs -c %t/pentium.c -o %t.o
// RUN: llvm-objdump --triple=ia16-none-elf -d %t.o | FileCheck %s --check-prefix=OBJECT
// RUN: %clang -target ia16-none-elf -march=8086 -O2 -mllvm -verify-machineinstrs -S %t/local-target.c -o - | FileCheck %s --check-prefix=LOCAL
// RUN: not %clang -target ia16-none-elf -march=80486 -c %t/rdtsc-486.c -o %t.bad.o 2>&1 | FileCheck %s --check-prefix=NEEDS586
// RUN: not %clang -target ia16-none-elf -march=80486 -c %t/cmpxchg8b-486.c -o %t.bad-cx8.o 2>&1 | FileCheck %s --check-prefix=NEEDSCX8
// RUN: not %clang -target ia16-none-elf -march=pentium -c %t/mmx-pentium.c -o %t.bad.o 2>&1 | FileCheck %s --check-prefix=NEEDSPMMX

// PENTIUM-MACRO: #define __i586__ 1
// PENTIUM-MACRO: #define __pentium__ 1
// PMMX-MACRO: #define __MMX__ 1
// PMMX-MACRO: #define __pentium_mmx__ 1

// The IA-16 C data model makes unsigned int i16 and unsigned long i32. Keep
// every architectural 32-bit scalar in the public intrinsic ABI at i32.
// IR-LABEL: define{{.*}} void @cpuid_leaf(i32
// IR: store i32 0, ptr{{.*}}, align 2
// IR: call{{.*}} @llvm.x86.ia16.cpuid(
// IR-LABEL: define{{.*}} void @cpuid_subleaf(i32
// IR: call{{.*}} @llvm.x86.ia16.cpuid(
// IR-LABEL: define{{.*}} i64 @read_tsc(
// IR: call{{.*}} @llvm.x86.ia16.rdtsc(
// IR-LABEL: define{{.*}} i64 @read_msr(i32
// IR: call{{.*}} @llvm.x86.ia16.rdmsr(
// IR-LABEL: define{{.*}} void @write_msr(i32
// IR: call{{.*}} @llvm.x86.ia16.wrmsr(
// IR-LABEL: define{{.*}} i32 @read_cr4(
// IR: call{{.*}} @llvm.x86.ia16.read.cr4(ptr addrspace(2)
// IR-LABEL: define{{.*}} void @write_cr4(i32
// IR: call{{.*}} @llvm.x86.ia16.write.cr4(ptr addrspace(2)
// IR-LABEL: define{{.*}} i8 @compare_exchange_qword(
// IR: call{{.*}} @llvm.x86.ia16.cmpxchg8b(

// The leaf-only interface has the conventional subleaf-zero contract. Do not
// let an arbitrary incoming ECX value select a different CPUID subleaf.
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

// OBJECT-LABEL: <cpuid_leaf>:
// OBJECT: cpuid
// OBJECT-LABEL: <cpuid_subleaf>:
// OBJECT: cpuid
// OBJECT: rdtsc
// OBJECT: rdmsr
// OBJECT: wrmsr
// OBJECT: movl %cr4, %eax
// OBJECT: movl %eax, %cr4
// OBJECT: lock
// OBJECT-NEXT: {{.*}}cmpxchg8b
// OBJECT: set{{e|z}}

// LOCAL: rdtsc
// LOCAL: movl %cr4, %eax
// LOCAL-LABEL: local_compare_exchange_qword:
// LOCAL-NOT: call
// LOCAL: lock{{.*}}cmpxchg8b
// LOCAL: set{{e|z}}
// LOCAL-NOT: call

// NEEDS586: error: always_inline function '__ia16_rdtsc' requires target feature 'cx8'
// NEEDSCX8: error: always_inline function '__ia16_cmpxchg8b' requires target feature 'cx8'
// NEEDSPMMX: error: instruction requires: Pentium MMX

//--- include-only.c
#include <x86intrin.h>

//--- pentium.c
#include <x86intrin.h>

_Static_assert(sizeof(unsigned int) == 2,
               "IA-16 unsigned int must remain 16 bits");
_Static_assert(sizeof(__ia16_u32) == 4,
               "Pentium scalar intrinsic operands must be 32 bits");
_Static_assert(__builtin_types_compatible_p(__ia16_u32, unsigned long),
               "the IA-16 architectural u32 type must use unsigned long");

void cpuid_leaf(__ia16_u32 leaf, __ia16_u32 *a, __ia16_u32 *b,
                __ia16_u32 *c, __ia16_u32 *d) {
  __ia16_cpuid(leaf, a, b, c, d);
}

void cpuid_subleaf(__ia16_u32 leaf, __ia16_u32 subleaf, __ia16_u32 *a,
                   __ia16_u32 *b, __ia16_u32 *c, __ia16_u32 *d) {
  __ia16_cpuid_count(leaf, subleaf, a, b, c, d);
}

unsigned long long read_tsc(void) { return __ia16_rdtsc(); }

unsigned long long read_msr(__ia16_u32 index) {
  return __ia16_rdmsr(index);
}

void write_msr(__ia16_u32 index, unsigned long long value) {
  __ia16_wrmsr(index, value);
}

__ia16_u32 read_cr4(void) { return __ia16_read_cr4(); }

void write_cr4(__ia16_u32 value) { __ia16_write_cr4(value); }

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
__ia16_u32 local_cr4(void) {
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
#include <x86intrin.h>
unsigned long long reject_rdtsc(void) { return __ia16_rdtsc(); }

//--- cmpxchg8b-486.c
#include <x86intrin.h>
unsigned char reject_cmpxchg8b(volatile unsigned long long *address,
                               unsigned long long *expected,
                               unsigned long long desired) {
  return __ia16_cmpxchg8b(address, expected, desired);
}

//--- mmx-pentium.c
void reject_mmx(void) { __asm__ volatile("paddw %mm0, %mm1"); }
