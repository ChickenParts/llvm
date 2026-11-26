// REQUIRES: x86-registered-target
// RUN: %clang -I %S/../../../lib/Headers -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang -I %S/../../../lib/Headers -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -I %S/../../../lib/Headers -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S -emit-llvm %s -o - | FileCheck %s --check-prefix=DIRECT-IR
// RUN: %clang -I %S/../../../lib/Headers -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S %s -o - | FileCheck %s --check-prefix=DIRECT-ASM
// RUN: %clang -I %S/../../../lib/Headers -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -O2 -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S -emit-llvm %s -o - | FileCheck %s --check-prefix=O2-IR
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

unsigned short direct_ss_push(ia16_regs_t *regs, unsigned short word,
                              unsigned long sft) {
  regs->ax = 0x1116;
  regs->es = (unsigned short)(sft >> 16);
  regs->di = (unsigned short)sft;
  __ia16_intcall_push(0x2f, word, (ss_regs_t)regs);
  return (regs->flags & 1u) ? regs->ax : 0;
}

unsigned short direct_ss_plain(ia16_regs_t *regs, unsigned long sft) {
  regs->ax = 0x1116;
  regs->es = (unsigned short)(sft >> 16);
  regs->di = (unsigned short)sft;
  __ia16_intcall(0x2f, (ss_regs_t)regs);
  return (regs->flags & 1u) ? regs->ax : 0;
}

// Nonlocal SS images are used directly; the pushed word is supplied in AX and
// pushed after caller state is saved, before the image's AX input is loaded.
// IR-LABEL: define{{.*}} void @pushed_ss(
// IR-NOT: alloca
// IR: tail call addrspace(0) void asm sideeffect
// IR-SAME: "{si},{ax},~{memory},~{dirflag},~{fpsr},~{flags}"
// IR-SAME: (i16 {{.*}}, i16 %word)

// Ordinary nonlocal SS calls also use the caller's image in place.
// IR-LABEL: define{{.*}} void @plain_ss(
// IR-NOT: alloca
// IR: tail call addrspace(0) void asm sideeffect
// IR-SAME: "{si},~{memory},~{dirflag},~{fpsr},~{flags}"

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
// ASM: #APP
// ASM: pushw %si
// ASM-NEXT: pushw %ax
// ASM-NEXT: movw %ss:(%si), %ax
// ASM: movw %ss:8(%si), %si
// ASM-NEXT: int $47
// ASM-NEXT: pushfw
// ASM: movw %ss:22(%bp), %si
// ASM: rep movsw
// ASM: addw $22, %sp

// A constant is also moved through AX because 8086 has no PUSH immediate.
// ASM-LABEL: pushed_constant:
// ASM-NOT: pushw $
// ASM: movw $13398, %ax
// ASM: #APP
// ASM: pushw %si
// ASM-NEXT: pushw %ax

// A 386-targeted function retains the existing full-width caller-preservation
// path while making the same word visible to the interrupt handler.
// I386-LABEL: pushed_ss:
// I386: pushw %ss:20(%si)
// I386: int $47
// I386: pushfw
// I386: movw %ss:22(%bp), %si
// I386: addw $22, %sp

// Nonlocal SS images are consumed and updated in place. The word input is a
// fixed AX operand and is pushed before the image's AX value is loaded.
// DIRECT-IR-LABEL: define{{.*}} i16 @direct_ss_push(
// DIRECT-IR-NOT: alloca
// DIRECT-IR: call{{.*}}void asm sideeffect
// DIRECT-IR-SAME: "{si},{ax},~{memory},~{dirflag},~{fpsr},~{flags}"
// DIRECT-IR: ret
// DIRECT-IR-LABEL: define{{.*}} i16 @direct_ss_plain(
// DIRECT-IR-NOT: alloca
// DIRECT-IR: call{{.*}}void asm sideeffect
// DIRECT-IR-SAME: "{si},~{memory},~{dirflag},~{fpsr},~{flags}"
// DIRECT-IR: ret

// The image offset stays in SI until the last register input is read. The
// pushed form places AX on the stack before reading AX from the image; both
// forms write all ten captured outputs back with one string copy.
// DIRECT-ASM-LABEL: direct_ss_push:
// DIRECT-ASM: pushw %ax
// DIRECT-ASM: pushw %ax
// DIRECT-ASM: movw %ss:(%si), %ax
// DIRECT-ASM: int $47
// DIRECT-ASM: pushfw
// DIRECT-ASM: rep movsw

// This direct image lowering is selected for -Oz. The ordinary -O2 path keeps
// scalar staging so existing optimization behavior is unchanged there.
// O2-IR-LABEL: define{{.*}} void @pushed_ss(
// O2-IR: alloca [5 x i16], align 2, addrspace(2)
// O2-IR-LABEL: define{{.*}} i16 @direct_ss_push(
// O2-IR: alloca [5 x i16], align 2, addrspace(2)
// DIRECT-ASM-LABEL: direct_ss_plain:
// DIRECT-ASM: movw %ss:(%si), %ax
// DIRECT-ASM: int $47
// DIRECT-ASM: pushfw
// DIRECT-ASM: rep movsw
