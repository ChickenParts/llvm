// REQUIRES: x86-registered-target
// RUN: %clang -I %S/../../../lib/Headers -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang -I %S/../../../lib/Headers -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -I %S/../../../lib/Headers -target ia16-pc-msdos -march=i386 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S %s -o - | FileCheck %s --check-prefix=I386
// RUN: %clang -I %S/../../../lib/Headers -target ia16-pc-msdos -march=8086 -mmemory-model=tiny -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -c %s -o %t.tiny.o
// RUN: %clang -I %S/../../../lib/Headers -target ia16-pc-msdos -march=8086 -mmemory-model=medium -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -c %s -o %t.medium.o
// RUN: %clang -I %S/../../../lib/Headers -target ia16-pc-msdos -march=8086 -mmemory-model=compact -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -c %s -o %t.compact.o
// RUN: %clang -I %S/../../../lib/Headers -target ia16-pc-msdos -march=8086 -mmemory-model=large -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -c %s -o %t.large.o

#include <ia16intrin.h>

typedef ia16_regs_t __attribute__((address_space(2))) *ss_regs_t;

void pushed_ss(unsigned short word, ss_regs_t regs) {
  __ia16_intcall_push(0x2f, word, regs);
}

void pushed_constant(ss_regs_t regs) {
  __ia16_intcall_push(0x2f, 0x3456, regs);
}

void plain_ss(unsigned short word, ss_regs_t regs) {
  (void)word;
  __ia16_intcall(0x2f, regs);
}

void pushed_far(unsigned short word, ia16_regs_t *regs) {
  __ia16_intcall_push(0x2f, word, regs);
}

// The SS-frame staging image holds the pushed word separately. The 8086
// lowering uses a memory PUSH immediately before INT and accounts for the
// extra word when recovering its saved SI and caller SP.
// IR-LABEL: define{{.*}} void @pushed_ss(
// IR: alloca [5 x i16], align 2, addrspace(2)
// IR: pushw %ss:8(%si)
// IR: int $$47
// IR: pushfw
// IR: movw %ss:18(%bp), %si
// IR: popw %ss:6(%si)

// Ordinary calls allocate no payload slot.
// IR-LABEL: define{{.*}} void @plain_ss(
// IR: alloca [4 x i16], align 2, addrspace(2)
// IR-NOT: pushw %ss:8(%si)

// A non-SS register image gets a private SS staging word, used without relying
// on the caller's DS or on PUSH immediate support.
// IR-LABEL: define{{.*}} void @pushed_far(
// IR: alloca [6 x i16], align 2, addrspace(2)
// IR: pushw %ss:10(%si)
// IR: int $$47
// IR: pushfw
// IR: movw %ss:18(%bp), %si
// IR: popw %ss:8(%si)
// IR: popw %es
// IR: popw %ds

// ASM-LABEL: pushed_ss:
// ASM: pushw %ss:8(%si)
// ASM-NEXT: movw{{.*}}%bx
// ASM: movw {{[^,]+}}, %bp
// ASM-NEXT: int $47
// ASM: pushfw
// ASM: popw %ss:6(%si)
// ASM-NEXT: movw %ax, %si
// ASM-NEXT: popw %ax
// ASM-NEXT: popw %bp
// ASM-NEXT: popw %es
// ASM-NEXT: popw %ds
// ASM-NEXT: popw %bp
// ASM-NEXT: popw %bp

// Even a constant uses the same 8086 memory PUSH; PUSH immediate is not an
// 8086 encoding.
// ASM-LABEL: pushed_constant:
// ASM-NOT: pushw $
// ASM: pushw %ss:8(%si)

// A 386-targeted function retains the existing full-width caller-preservation
// path while making the same word visible to the interrupt handler.
// I386-LABEL: pushed_ss:
// I386: pushw %ss:20(%si)
// I386: int $47
// I386: pushfw
// I386: movw %ss:22(%bp), %si
// I386: addw $22, %sp
