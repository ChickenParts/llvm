// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small -std=gnu23 -O0 -mllvm -verify-machineinstrs -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small -std=gnu23 -O2 -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=tiny -std=gnu23 -O2 -c %s -o /dev/null
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small -std=gnu23 -O2 -c %s -o /dev/null
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=medium -std=gnu23 -O2 -c %s -o /dev/null
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=compact -std=gnu23 -O2 -c %s -o /dev/null
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=large -std=gnu23 -O2 -c %s -o /dev/null

#include <ia16intrin.h>

static_assert(sizeof(ia16_regs32_t) == 28);
static_assert(__builtin_offsetof(ia16_regs32_t, eax) == 0);
static_assert(__builtin_offsetof(ia16_regs32_t, ebx) == 4);
static_assert(__builtin_offsetof(ia16_regs32_t, ecx) == 8);
static_assert(__builtin_offsetof(ia16_regs32_t, edx) == 12);
static_assert(__builtin_offsetof(ia16_regs32_t, si) == 16);
static_assert(__builtin_offsetof(ia16_regs32_t, flags) == 26);

__attribute__((target("arch=i386,no-x87")))
void e820_call(ia16_regs32_t *regs) {
  __ia16_intcall32(0x15, regs);
}

// This independent 16-bit API stays available at the translation-unit's
// 8086 baseline in every memory-model codegen lane below.
void legacy_16bit_call(ia16_regs_t *regs) { __ia16_intcall(0x15, regs); }

// IR-LABEL: define{{.*}} void @e820_call(
// IR: alloca [14 x i16], align 2, addrspace(2)
// IR: call{{.*}}void asm sideeffect
// IR-SAME: pushl %eax
// IR-SAME: int $$21
// IR-SAME: movl %ss:0(%bp), %eax
// IR-SAME: movl %eax, %ss:0(%si)

// ASM-LABEL: e820_call:
// ASM: pushl %eax
// ASM-NEXT: pushl %ebx
// ASM-NEXT: pushl %ecx
// ASM-NEXT: pushl %edx
// ASM-NEXT: pushl %edi
// ASM-NEXT: pushl %ebp
// ASM-NEXT: pushl %esi
// ASM-NEXT: pushw %ds
// ASM-NEXT: pushw %es
// ASM: int $21
// ASM: pushfw
// ASM-NEXT: pushw %es
// ASM-NEXT: pushw %ds
// ASM-NEXT: pushw %bp
// ASM-NEXT: pushw %di
// ASM-NEXT: pushw %si
// ASM-NEXT: pushl %edx
// ASM-NEXT: pushl %ecx
// ASM-NEXT: pushl %ebx
// ASM-NEXT: pushl %eax
// ASM: movl %ss:(%bp), %eax
// ASM: movl %eax, %ss:(%si)
// ASM: leaw 28(%bp), %sp
// ASM-NEXT: popw %es
// ASM-NEXT: popw %ds
// ASM: popl %esi
// ASM-NEXT: popl %ebp
// ASM-NEXT: popl %edi
// ASM-NEXT: popl %edx
// ASM-NEXT: popl %ecx
// ASM-NEXT: popl %ebx
// ASM-NEXT: popl %eax
// ASM-NEXT: cld
