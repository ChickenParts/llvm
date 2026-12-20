// REQUIRES: x86-registered-target
// RUN: %clang -I %S/../../../lib/Headers -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR --implicit-check-not=' asm '
// RUN: %clang -I %S/../../../lib/Headers -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S %s -o - | FileCheck %s --check-prefix=ASM --implicit-check-not=#APP
// RUN: %clang -I %S/../../../lib/Headers -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S -emit-llvm %s -o - | FileCheck %s --check-prefix=DIRECT-IR --implicit-check-not=' asm '
// RUN: %clang -I %S/../../../lib/Headers -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S %s -o - | FileCheck %s --check-prefix=DIRECT-ASM --implicit-check-not=#APP
// RUN: %clang -I %S/../../../lib/Headers -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -O2 -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S -emit-llvm %s -o - | FileCheck %s --check-prefix=O2-IR --implicit-check-not=' asm '
// RUN: %clang -I %S/../../../lib/Headers -target ia16-pc-msdos -march=i386 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S %s -o - | FileCheck %s --check-prefix=I386 --implicit-check-not=#APP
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

void pushed_data(unsigned short word, ia16_regs_t *regs) {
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
// IR: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 47, i8 12, i8 2)

// Ordinary nonlocal SS calls also use the caller's image in place.
// IR-LABEL: define{{.*}} void @plain_ss(
// IR-NOT: alloca
// IR: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 47, i8 8, i8 2)

// The ordinary small-model data pointer supplies a DS-relative image offset.
// IR-LABEL: define{{.*}} void @pushed_data(
// IR-NOT: alloca
// IR: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 47, i8 12, i8 0)

// ASM-LABEL: pushed_ss:
// ASM: callw __ia16_firmware_frame

// A constant is passed in DX to the shared helper, which moves the pushed
// word to AX because 8086 has no PUSH immediate.
// ASM-LABEL: pushed_constant:
// ASM-NOT: pushw $
// ASM: movw $13398, %dx
// ASM: callw __ia16_firmware_frame

// ASM-LABEL: __ia16_firmware_frame:
// ASM: movw %dx, %ax
// ASM: pushw %es
// ASM-NEXT: pushw %si
// ASM-NEXT: pushw %ax
// ASM-NEXT: movw %ss:(%si), %ax
// ASM: movw %ss:8(%si), %si
// ASM-NEXT: int $47
// ASM-NEXT: pushfw
// ASM: movw %ss:22(%bp), %si
// ASM: rep{{[; ]}}movsw
// ASM-NEXT: leaw 22(%bp), %sp

// A 386-targeted function retains the existing full-width caller-preservation
// path while making the same word visible to the interrupt handler.
// I386-LABEL: pushed_ss:
// I386: callw __ia16_firmware_frame
// I386-LABEL: __ia16_firmware_frame:
// I386: pushw %ss:20(%si)
// I386: int $47
// I386: pushfw
// I386: movw %ss:22(%bp), %si
// I386: addw $22, %sp

// Nonlocal SS images are consumed and updated in place. The word input is a
// fixed AX operand and is pushed before the image's AX value is loaded.
// DIRECT-IR-LABEL: define{{.*}} i16 @direct_ss_push(
// DIRECT-IR-NOT: alloca
// DIRECT-IR: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 47, i8 12, i8 2)
// DIRECT-IR: ret
// DIRECT-IR-LABEL: define{{.*}} i16 @direct_ss_plain(
// DIRECT-IR-NOT: alloca
// DIRECT-IR: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 47, i8 8, i8 2)
// DIRECT-IR: ret

// The pushed form calls the shared helper checked above. The unpushed form
// still reads the image directly and copies all ten captured outputs back.
// DIRECT-ASM-LABEL: direct_ss_push:
// DIRECT-ASM: callw __ia16_firmware_frame

// This direct image lowering is selected for -Oz. The ordinary -O2 path keeps
// scalar staging so existing optimization behavior is unchanged there.
// O2-IR-LABEL: define{{.*}} void @pushed_ss(
// O2-IR: alloca [6 x i16], align 2, addrspace(2)
// O2-IR-LABEL: define{{.*}} void @pushed_data(
// O2-IR: alloca [6 x i16], align 2, addrspace(2)
// O2-IR-LABEL: define{{.*}} i16 @direct_ss_push(
// O2-IR: alloca [6 x i16], align 2, addrspace(2)
// DIRECT-ASM-LABEL: direct_ss_plain:
// DIRECT-ASM: movw %ss:(%si), %ax
// DIRECT-ASM: int $47
// DIRECT-ASM: pushfw
// DIRECT-ASM: rep{{[; ]}}movsw
