// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=i386 -mmemory-model=tiny \
// RUN:   -std=gnu23 -ffreestanding -fno-builtin -I %S/../../../lib/Headers \
// RUN:   -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-none-elf -march=i386 -mmemory-model=small \
// RUN:   -std=gnu23 -ffreestanding -fno-builtin -I %S/../../../lib/Headers \
// RUN:   -O0 -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-none-elf -march=i386 -mmemory-model=tiny \
// RUN:   -std=gnu23 -ffreestanding -fno-builtin -I %S/../../../lib/Headers \
// RUN:   -Oz -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --check-prefix=ASM

#include <ia16intrin.h>

void builtin_copy(unsigned short dst_selector, __ia16_u32 dst_offset,
                  unsigned short src_selector, __ia16_u32 src_offset,
                  __ia16_u32 nbytes, unsigned char backward) {
  __builtin_ia16_pm_memmove32(dst_selector, dst_offset, src_selector,
                              src_offset, nbytes, backward);
}

void wrapper_copy(unsigned short dst_selector, __ia16_u32 dst_offset,
                  unsigned short src_selector, __ia16_u32 src_offset,
                  __ia16_u32 nbytes, unsigned char backward) {
  __ia16_pm_memmove32(dst_selector, dst_offset, src_selector, src_offset,
                      nbytes, backward);
}

// IR-LABEL: define{{.*}} void @builtin_copy(
// IR: alloca [17 x i8], align 2, addrspace(2)
// IR: call addrspace(1) void @llvm.x86.ia16.pm.memmove32(ptr addrspace(2)
// IR-LABEL: define{{.*}} void @wrapper_copy(
// IR: call addrspace(1) void @llvm.x86.ia16.pm.memmove32(ptr addrspace(2)

// Both selector loads occur before the copy. No stack access is emitted while
// either selector is borrowed; the selectors are restored before flags and DF.
// ASM-LABEL: builtin_copy:
// ASM: pushf
// ASM: movw {{.*}}, %ds
// ASM: movw {{.*}}, %es
// ASM: rep
// ASM: movsl
// ASM: movw {{.*}}, %ds
// ASM: movw {{.*}}, %es
// ASM: popf
// ASM: cld
// ASM-LABEL: wrapper_copy:
// ASM: pushf
// ASM: movw {{.*}}, %ds
// ASM: movw {{.*}}, %es
// ASM: rep
// ASM: movsl
// ASM: movw {{.*}}, %ds
// ASM: movw {{.*}}, %es
// ASM: popf
// ASM: cld
