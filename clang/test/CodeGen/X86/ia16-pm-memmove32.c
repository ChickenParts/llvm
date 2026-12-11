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

// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small \
// RUN:   -std=gnu23 -ffreestanding -fno-builtin -I %S/../../../lib/Headers \
// RUN:   -Oz -mllvm -verify-machineinstrs -mllvm -stop-after=finalize-isel \
// RUN:   -S %s -o - | FileCheck %s --check-prefix=MIR

#include <ia16intrin.h>

__attribute__((target("arch=i386"))) void builtin_copy(unsigned short dst_selector, __ia16_u32 dst_offset,
                  unsigned short src_selector, __ia16_u32 src_offset,
                  __ia16_u32 nbytes, unsigned char backward) {
  __builtin_ia16_pm_memmove32(dst_selector, dst_offset, src_selector,
                              src_offset, nbytes, backward);
}

__attribute__((target("arch=i386"))) void wrapper_copy(unsigned short dst_selector, __ia16_u32 dst_offset,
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

__attribute__((target("arch=i386")))
int copy_after_cr0(__ia16_u32 dst, __ia16_u32 src, __ia16_u32 nbytes,
                   unsigned char backward) {
  __ia16_u32 cr0 = __ia16_read_cr0();
  __ia16_pm_memmove32(0x18, dst, 0x18, src, nbytes, backward);
  return __ia16_read_cr0() != cr0;
}

// MIR-LABEL: name: copy_after_cr0
// MIR: IA16_READ_CR0
// MIR: MOV32rm {{.*}}load (s32) from %ir.ia16.cr0
// MIR: IA16_PM_MEMMOVE32 $si, $ax, $edi, $dx, $esi, $ecx, $bl
// MIR: IA16_READ_CR0
// MIR: MOV32rm {{.*}}load (s32) from %ir.ia16.cr0

__attribute__((target("arch=i386")))
int equal_flags(__ia16_u32 before) {
  return __ia16_read_eflags() == before;
}

// MIR-LABEL: name: equal_flags
// MIR: IA16_READ_EFLAGS32
// MIR: MOV32rm {{.*}}load (s32) from %ir.ia16.scalar.read
