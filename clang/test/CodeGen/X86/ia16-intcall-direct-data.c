// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=small -Oz -ffreestanding -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR --implicit-check-not=' asm '
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=small -Oz -ffreestanding -S %s -o - | FileCheck %s --check-prefix=ASM --implicit-check-not=#APP

#include <ia16intrin.h>

typedef ia16_regs_t __attribute__((address_space(3))) *far_regs_t;

void near_push(ia16_regs_t *regs, unsigned short word) {
  __ia16_intcall_push(0x2f, word, regs);
}

void far_push(far_regs_t regs, unsigned short word) {
  __ia16_intcall_push(0x2f, word, regs);
}

// An opaque image needs all its register inputs and writebacks. Pass the
// existing offset (and segment for the far case) to one memory operation.
// IR-LABEL: define {{.*}} @near_push(
// IR-NOT: alloca
// IR: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 47, i8 12, i8 0)
// IR-NOT: store
// IR: ret void
// IR-LABEL: define {{.*}} @far_push(
// IR-NOT: alloca
// IR: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 47, i8 12, i8 3)
// IR-NOT: store
// IR: ret void

// Load through the actual image segment while it is still usable. Recover
// the original image segment from the stack after the handler clobbers DS/ES.
// ASM-LABEL: near_push:
// ASM: movw (%si), %ax
// ASM: pushw 8(%si)
// ASM-NEXT: movw 14(%si), %ds
// ASM-NEXT: popw %si
// ASM-NEXT: int $47
// ASM: pushw %ss:26(%bp)
// ASM-NEXT: popw %es
// ASM: rep{{[; ]}}movsw
// ASM-LABEL: far_push:
// ASM: movw %bx, %es
// ASM-NEXT: movw %es:(%si), %ax
// ASM: pushw %es:8(%si)
// ASM-NEXT: movw %es:16(%si), %es
// ASM-NEXT: popw %si
// ASM-NEXT: int $47
// ASM: pushw %ss:36(%bp)
// ASM-NEXT: popw %es
// ASM: rep{{[; ]}}movsw
