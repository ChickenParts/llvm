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

unsigned short ax_only(void) { return __ia16_intcall_ax(0x16, 0); }

unsigned short ax_dynamic(unsigned short ax) {
  return __ia16_intcall_ax(0x16, ax);
}

unsigned short ax_frame_pointer(unsigned short ax) {
  volatile unsigned short caller_value = ax;
  unsigned short result = __ia16_intcall_ax(0x16, caller_value);
  return caller_value ^ result;
}

// The only exposed firmware result is AX. All other GPRs and memory are
// opaque effects; BP and the C data segments are physically restored.
// IR-LABEL: define dso_local i16 @ax_only()
// IR-NOT: asm
// IR: call{{.*}} i16 @llvm.x86.ia16.firmware.int.ax(i8 22, i16 0)
// IR-LABEL: define dso_local i16 @ax_dynamic(
// IR-SAME: i16 noundef [[AX:%[a-zA-Z0-9_.]+]])
// IR-NOT: asm
// IR: call{{.*}} i16 @llvm.x86.ia16.firmware.int.ax(i8 22, i16 [[AX]])

// An AX-only INT 16h preserves BP and both data segments, and clears DF before
// returning to C.
// ASM-LABEL: ax_only:
// ASM-NOT: #APP
// ASM: pushw %bp
// ASM-NEXT: pushw %ds
// ASM-NEXT: pushw %es
// ASM-NEXT: int $22
// ASM-NEXT: cld
// ASM-NEXT: popw %es
// ASM-NEXT: popw %ds
// ASM-NEXT: popw %bp
// ASM: retw

// The same preservation is present with an active frame pointer; its value is
// available again after the interrupt sequence for the volatile local.
// FP-ASM-LABEL: ax_frame_pointer:
// FP-ASM: pushw %bp
// FP-ASM-NEXT: movw %sp, %bp
// FP-ASM-NOT: #APP
// FP-ASM: pushw %bp
// FP-ASM-NEXT: pushw %ds
// FP-ASM-NEXT: pushw %es
// FP-ASM-NEXT: int $22
// FP-ASM-NEXT: cld
// FP-ASM-NEXT: popw %es
// FP-ASM-NEXT: popw %ds
// FP-ASM-NEXT: popw %bp
// FP-ASM-NOT: #NO_APP
// FP-ASM: popw %bp

// GPR32 targets physically preserve the other full-width registers. Save
// EAX, then replace only the low word in its saved stack slot with AX.
// WIDE-IR-LABEL: define dso_local i16 @ax_only()
// WIDE-IR-NOT: asm
// WIDE-IR: call{{.*}} i16 @llvm.x86.ia16.firmware.int.ax(i8 22, i16
// WIDE-ASM-LABEL: ax_only:
// WIDE-ASM: pushl %ebx
// WIDE-ASM: pushl %ebp
// WIDE-ASM: pushl %eax
// WIDE-ASM: int $22
// WIDE-ASM: movw %sp, %bp
// WIDE-ASM: movw %ax, {{(%ss:)?}}(%bp)
// WIDE-ASM: popl %eax
// WIDE-ASM: popl %ebp
// WIDE-ASM: popl %ebx
