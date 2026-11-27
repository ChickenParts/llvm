// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -I %S/../../../lib/Headers -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR --implicit-check-not=' asm '
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -I %S/../../../lib/Headers -S %s -o - | FileCheck %s --check-prefix=ASM --implicit-check-not=#APP
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fno-omit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -I %S/../../../lib/Headers -S %s -o - | FileCheck %s --check-prefix=FP-ASM --implicit-check-not=#APP
// RUN: %clang -target ia16-pc-msdos -march=i386 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -I %S/../../../lib/Headers -S -emit-llvm %s -o - | FileCheck %s --check-prefix=WIDE-IR --implicit-check-not=' asm '
// RUN: %clang -target ia16-pc-msdos -march=i386 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -I %S/../../../lib/Headers -S %s -o - | FileCheck %s --check-prefix=WIDE-ASM --implicit-check-not=#APP
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=tiny -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -I %S/../../../lib/Headers -c %s -o %t.tiny.o
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -I %S/../../../lib/Headers -c %s -o %t.small.o
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=medium -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -I %S/../../../lib/Headers -c %s -o %t.medium.o
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=compact -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -I %S/../../../lib/Headers -c %s -o %t.compact.o
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=large -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -I %S/../../../lib/Headers -c %s -o %t.large.o

#include <ia16intrin.h>

unsigned long ax_flags_const(void) {
  return __ia16_intcall_ax_flags(0x16, 0x0100);
}

unsigned long ax_flags_dynamic(unsigned short ax) {
  return __ia16_intcall_ax_flags(0x16, ax);
}

unsigned long ax_flags_frame_pointer(unsigned short ax) {
  volatile unsigned short caller_value = ax;
  unsigned long result = __ia16_intcall_ax_flags(0x16, caller_value);
  return caller_value ^ result;
}

// The builtin returns packed FLAGS:AX and captures FLAGS before CLD.
// IR-LABEL: define dso_local i32 @ax_flags_const()
// IR-NOT: asm
// IR: call{{.*}} { i16, i16 } @llvm.x86.ia16.firmware.int.ax.flags(i8 22, i16 256)
// IR-LABEL: define dso_local i32 @ax_flags_dynamic(
// IR-SAME: i16 noundef [[AX:%[a-zA-Z0-9_.]+]])
// IR-NOT: asm
// IR: call{{.*}} { i16, i16 } @llvm.x86.ia16.firmware.int.ax.flags(i8 22, i16 [[AX]])

// Both outputs are in AX and DX; BP and both data segments are restored.
// ASM-LABEL: ax_flags_const:
// ASM-NOT: #APP
// ASM: pushw %bp
// ASM-NEXT: pushw %ds
// ASM-NEXT: pushw %es
// ASM-NEXT: int $22
// ASM-NEXT: pushfw
// ASM-NEXT: popw %dx
// ASM-NEXT: cld
// ASM-NEXT: popw %es
// ASM-NEXT: popw %ds
// ASM-NEXT: popw %bp
// ASM: retw

// An active C frame pointer is also restored across the interrupt.
// FP-ASM-LABEL: ax_flags_frame_pointer:
// FP-ASM: pushw %bp
// FP-ASM-NEXT: movw %sp, %bp
// FP-ASM-NOT: #APP
// FP-ASM: pushw %bp
// FP-ASM-NEXT: pushw %ds
// FP-ASM-NEXT: pushw %es
// FP-ASM-NEXT: int $22
// FP-ASM-NEXT: pushfw
// FP-ASM-NEXT: popw %dx
// FP-ASM-NEXT: cld
// FP-ASM-NEXT: popw %es
// FP-ASM-NEXT: popw %ds
// FP-ASM-NEXT: popw %bp
// FP-ASM: popw %bp

// Wide targets preserve the upper halves of EAX and EDX while returning the
// low words as AX and FLAGS. Other GPRs, DS, ES and BP are restored as well.
// WIDE-IR-LABEL: define dso_local i32 @ax_flags_const()
// WIDE-IR-NOT: asm
// WIDE-IR: call{{.*}} { i16, i16 } @llvm.x86.ia16.firmware.int.ax.flags(i8 22, i16
// WIDE-ASM-LABEL: ax_flags_const:
// WIDE-ASM: pushl %edx
// WIDE-ASM: int $22
// WIDE-ASM: pushfw
// WIDE-ASM: movw {{(%ss:)?}}(%bp), %dx
// WIDE-ASM: movw %dx, {{(%ss:)?}}2(%bp)
// WIDE-ASM: movw %ax, {{(%ss:)?}}6(%bp)
// WIDE-ASM: popl %edx
// WIDE-ASM: popl %eax
// WIDE-ASM: cld
