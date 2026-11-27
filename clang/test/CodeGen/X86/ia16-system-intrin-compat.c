// REQUIRES: x86-registered-target
// RUN: split-file %s %t
// RUN: %clang -target ia16-none-elf -march=pentium \
// RUN:   -Werror=incompatible-pointer-types -O0 -S -emit-llvm \
// RUN:   %t/compat.c -o - | FileCheck %s --check-prefix=IR --implicit-check-not="asm sideeffect"
// RUN: %clang -target ia16-none-elf -march=pentium \
// RUN:   -Werror=incompatible-pointer-types -O2 -S \
// RUN:   -mllvm -verify-machineinstrs %t/compat.c -o - | FileCheck %s --check-prefix=ASM --implicit-check-not="#APP"
// RUN: %clang -target ia16-none-elf -march=pentium \
// RUN:   -Werror=incompatible-pointer-types -O2 -c \
// RUN:   -mllvm -verify-machineinstrs %t/compat.c -o %t.o
// RUN: llvm-objdump --triple=ia16-none-elf -d %t.o | FileCheck %s --check-prefix=OBJECT
// RUN: %clang -target ia16-none-elf -march=pentium -x c++ -std=c++17 \
// RUN:   -Werror -fsyntax-only %t/compat.c
// RUN: not %clang -target ia16-none-elf -march=pentium \
// RUN:   -Werror=incompatible-pointer-types -fsyntax-only \
// RUN:   %t/int-array.c 2>&1 | FileCheck %s --check-prefix=BAD-ARRAY

// IR-LABEL: define{{.*}} void @compat_cpuid(ptr{{.*}}, i32
// IR: store i32 0, ptr{{.*}}, align 2
// IR: call{{.*}} @llvm.x86.ia16.cpuid(
// IR-LABEL: define{{.*}} void @compat_cpuidex(ptr{{.*}}, i32{{.*}}, i32
// IR: call{{.*}} @llvm.x86.ia16.cpuid(
// IR-LABEL: define{{.*}} i64 @compat_read_msr(i32
// IR: call{{.*}} @llvm.x86.ia16.rdmsr(
// IR-LABEL: define{{.*}} void @compat_write_msr(i32
// IR: call{{.*}} @llvm.x86.ia16.wrmsr(
// IR-LABEL: define{{.*}} i32 @compat_read_cr4(
// IR: call{{.*}} @llvm.x86.ia16.read.cr4(ptr addrspace(2)
// IR-LABEL: define{{.*}} void @compat_write_cr4(i32
// IR: call{{.*}} @llvm.x86.ia16.write.cr4(ptr addrspace(2)
// IR-LABEL: define{{.*}} i64 @legacy_read_msr(i32
// IR: call{{.*}} @llvm.x86.ia16.rdmsr(
// IR-LABEL: define{{.*}} void @legacy_write_msr(i32
// IR: call{{.*}} @llvm.x86.ia16.wrmsr(
// IR-LABEL: define{{.*}} i32 @legacy_read_cr4(
// IR: call{{.*}} @llvm.x86.ia16.read.cr4(ptr addrspace(2)
// IR-LABEL: define{{.*}} void @legacy_write_cr4(i32
// IR: call{{.*}} @llvm.x86.ia16.write.cr4(ptr addrspace(2)

// ASM-LABEL: compat_cpuid:
// ASM: cpuid
// ASM-LABEL: compat_cpuidex:
// ASM: cpuid
// ASM-LABEL: compat_rdtsc:
// ASM: rdtsc
// ASM-LABEL: compat_rdtsc_single_underscore:
// ASM: rdtsc
// ASM-LABEL: compat_read_msr:
// ASM: rdmsr
// ASM-LABEL: compat_write_msr:
// ASM: wrmsr
// ASM-LABEL: compat_read_cr4:
// ASM: movl %cr4, %eax
// ASM-LABEL: compat_write_cr4:
// ASM: movl %eax, %cr4
// ASM-LABEL: legacy_read_msr:
// ASM: rdmsr
// ASM-LABEL: legacy_write_msr:
// ASM: wrmsr
// ASM-LABEL: legacy_read_cr4:
// ASM: movl %cr4, %eax
// ASM-LABEL: legacy_write_cr4:
// ASM: movl %eax, %cr4

// OBJECT: <compat_cpuid>:
// OBJECT: cpuid
// OBJECT: <compat_cpuidex>:
// OBJECT: cpuid
// OBJECT: <compat_rdtsc>:
// OBJECT: rdtsc
// OBJECT: <compat_read_msr>:
// OBJECT: rdmsr
// OBJECT: <compat_write_msr>:
// OBJECT: wrmsr
// OBJECT: <compat_read_cr4>:
// OBJECT: movl %cr4, %eax
// OBJECT: <compat_write_cr4>:
// OBJECT: movl %eax, %cr4

// BAD-ARRAY: error: incompatible pointer types

//--- compat.c
#include <x86intrin.h>

#if defined(__cplusplus)
static_assert(sizeof(unsigned int) == 2,
              "IA-16 unsigned int must remain 16 bits");
static_assert(sizeof(__ia16_u32) == 4,
              "IA-16 system intrinsics require 32-bit scalar lanes");
#else
_Static_assert(sizeof(unsigned int) == 2,
               "IA-16 unsigned int must remain 16 bits");
_Static_assert(sizeof(__ia16_u32) == 4,
               "IA-16 system intrinsics require 32-bit scalar lanes");
#endif

void compat_cpuid(__ia16_u32 registers[4], __ia16_u32 leaf) {
  __cpuid(registers, leaf);
}

void compat_cpuidex(__ia16_u32 registers[4], __ia16_u32 leaf,
                    __ia16_u32 subleaf) {
  __cpuidex(registers, leaf, subleaf);
}

unsigned long long compat_rdtsc(void) { return __rdtsc(); }

unsigned long long compat_rdtsc_single_underscore(void) { return _rdtsc(); }

unsigned long long compat_read_msr(__ia16_u32 index) {
  return __readmsr(index);
}

void compat_write_msr(__ia16_u32 index, unsigned long long value) {
  __writemsr(index, value);
}

__ia16_u32 compat_read_cr4(void) { return __readcr4(); }

void compat_write_cr4(__ia16_u32 value) { __writecr4(value); }

unsigned long long legacy_read_msr(__ia16_u32 index) {
  return __ia16_readmsr(index);
}

void legacy_write_msr(__ia16_u32 index, unsigned long long value) {
  __ia16_writemsr(index, value);
}

__ia16_u32 legacy_read_cr4(void) { return __ia16_readcr4(); }

void legacy_write_cr4(__ia16_u32 value) { __ia16_writecr4(value); }

//--- int-array.c
#include <x86intrin.h>

void reject_truncating_cpuid_array(unsigned int registers[4],
                                   unsigned int leaf) {
  __cpuid(registers, leaf);
}
