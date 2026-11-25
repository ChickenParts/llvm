// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S -emit-llvm %s -o - | FileCheck %s --check-prefix=AXBX-IR
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S %s -o - | FileCheck %s --check-prefix=AXBX-ASM
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=tiny -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -c %s -o %t.tiny.o
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -c %s -o %t.small.o
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=medium -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -c %s -o %t.medium.o
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=compact -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -c %s -o %t.compact.o
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=large -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -c %s -o %t.large.o
// RUN: %clang -target ia16-pc-msdos -march=i386 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -S -emit-llvm %s -o - | FileCheck %s --check-prefix=WIDE
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fno-omit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -fwatcom-compat -c %s -o %t.bp.o

#include <ia16intrin.h>

typedef __ia16_regs __attribute__((address_space(2))) *ss_regs_ptr;
typedef __ia16_regs __attribute__((address_space(3))) *far_regs_ptr;

unsigned short key(void) {
  ia16_regs_t regs = {.ax = 0};
  __ia16_intcall(0x16, (ss_regs_ptr)&regs);
  return regs.ax;
}

unsigned short key_far_stack_cast(void) {
  ia16_regs_t regs = {.ax = 0};
  __ia16_intcall(0x16, (ss_regs_ptr)(far_regs_ptr)&regs);
  return regs.ax;
}

void ss_frame(ss_regs_ptr regs) { __ia16_intcall(0x15, regs); }

unsigned short bp_si_result(void) {
  ia16_regs_t regs = {.ax = 0};
  __ia16_intcall(0x15, (ss_regs_ptr)&regs);
  return regs.bp ^ regs.si;
}

void full_frame(far_regs_ptr regs) { __ia16_intcall(0x15, regs); }

void axbx_only(void) {
  __ia16_intcall_axbx(0x16, 0x1111, 0x2222);
}

// AX/BX/CX/DX/DI/SI outputs are exposed as register values. The SS-frame path
// keeps its five remaining inputs scalar and uses a four-word private record
// for BP/DS/ES/FLAGS outputs; caller DS/ES are preserved on the stack.
// BP/DS/ES/FLAGS remain SS-staged; BP is restored before generated C code uses
// its frame pointer. Memory clobbers describe unrestricted BIOS memory effects.
// IR-LABEL: define dso_local i16 @key()
// IR: alloca [4 x i16], align 2, addrspace(2)
// IR: call addrspace(0) { i16, i16, i16, i16, i16, i16 } asm sideeffect
// IR-SAME: "=&{ax},=&{bx},=&{cx},=&{dx},=&{di},=&{si},5,0,2,3,4,imr,imr,imr,imr,imr,~{memory},~{dirflag},~{fpsr},~{flags}"
// IR-LABEL: define dso_local i16 @key_far_stack_cast()
// IR: call addrspace(0) { i16, i16, i16, i16, i16, i16 } asm sideeffect
// IR-SAME: "=&{ax},=&{bx},=&{cx},=&{dx},=&{di},=&{si},5,0,2,3,4,imr,imr,imr,imr,imr,~{memory},~{dirflag},~{fpsr},~{flags}"
// IR-LABEL: define dso_local void @ss_frame(
// IR: call addrspace(0) { i16, i16, i16, i16, i16, i16 } asm sideeffect
// IR-SAME: "=&{ax},=&{bx},=&{cx},=&{dx},=&{di},=&{si},5,0,2,3,4,imr,imr,imr,imr,imr,~{memory},~{dirflag},~{fpsr},~{flags}"
// IR-LABEL: define dso_local i16 @bp_si_result()
// IR: call addrspace(0) { i16, i16, i16, i16, i16, i16 } asm sideeffect
// IR-SAME: "=&{ax},=&{bx},=&{cx},=&{dx},=&{di},=&{si},5,0,2,3,4,imr,imr,imr,imr,imr,~{memory},~{dirflag},~{fpsr},~{flags}"
// IR: [[SI:%.*]] = extractvalue { i16, i16, i16, i16, i16, i16 } {{.*}}, 5
// IR: [[BP:%.*]] = load i16, ptr addrspace(2) %ia16.intcall, align 2
// IR: xor i16 [[BP]], [[SI]]
// The far-frame fallback still snapshots all five inputs into its seven-word
// private image before entering the opaque operation.
// IR-LABEL: define dso_local void @full_frame(
// IR: alloca [5 x i16], align 2, addrspace(2)
// IR: call addrspace(0) { i16, i16, i16, i16, i16, i16 } asm sideeffect
// IR-SAME: "={ax},={bx},={cx},={dx},={di},={si},5,0,2,3,4,~{memory},~{dirflag},~{fpsr},~{flags}"
// A no-output AX/BX-only call exposes the BIOS register effects to register
// allocation while retaining AX and BX as tied inputs.
// AXBX-IR-LABEL: define dso_local void @axbx_only()
// AXBX-IR: tail call addrspace(0) { i16, i16 } asm sideeffect
// AXBX-IR-SAME: "={ax},={bx},0,1,~{cx},~{dx},~{si},~{di},~{memory},~{dirflag},~{fpsr},~{flags}"
// AXBX-IR-SAME: (i16 4369, i16 8738)
// AXBX-ASM-LABEL: axbx_only:
// AXBX-ASM-NOT: pushw %ax
// AXBX-ASM-NOT: pushw %cx
// AXBX-ASM-NOT: pushw %dx
// AXBX-ASM: pushw %bp
// AXBX-ASM-NOT: pushw %ax
// AXBX-ASM-NOT: pushw %bx
// AXBX-ASM-NOT: pushw %cx
// AXBX-ASM-NOT: pushw %dx
// AXBX-ASM-NOT: pushw %di
// AXBX-ASM-NOT: pushw %si
// AXBX-ASM: pushw %ds
// AXBX-ASM: pushw %es
// AXBX-ASM-NOT: pushw %si
// AXBX-ASM: int $22
// AXBX-ASM: cld
// AXBX-ASM: popw %es
// AXBX-ASM: popw %ds
// AXBX-ASM: popw %bp
// AXBX-ASM: retw
// The legacy 16-bit frame path remains in use when GPR32 are enabled.
// WIDE-LABEL: define dso_local i16 @key()
// WIDE: alloca [10 x i16]
// WIDE: call addrspace(0) void asm sideeffect
// WIDE-NOT: call { i16, i16, i16, i16, i16, i16 } asm sideeffect
// WIDE-LABEL: define dso_local void @axbx_only()
// WIDE: call addrspace(0) void asm sideeffect
// WIDE-SAME: "{ax},{bx},~{memory},~{dirflag},~{fpsr},~{flags}"
// WIDE-SAME: (i16 4369, i16 8738)

// Keep the BIOS-returned AX in the constrained output. The obsolete image
// initialization and whole-frame string copy must not return.
// ASM-LABEL: key:
// ASM-NOT: memset.loop
// ASM-NOT: rep movsw
// The constant BX/SI/BP inputs remain immediate operands.
// ASM: movw $0, %bx
// ASM-NEXT: movw $0, %si
// ASM-NEXT: movw $0, %bp
// ASM: int $22
// ASM-NOT: rep movsw
// Pop BP, DS, ES and FLAGS straight into their private SS slots. The returned
// SI and AX survive the pops and the compiler's frame pointer is restored.
// ASM: movw %ss:16(%bp), %si
// ASM-NEXT: popw %ax
// ASM-NEXT: popw %ss:(%si)
// ASM-NEXT: popw %ss:2(%si)
// ASM-NEXT: popw %ss:4(%si)
// ASM-NEXT: popw %ss:6(%si)
// ASM-NEXT: movw %ax, %si
// ASM-NEXT: popw %ax
// ASM-NEXT: popw %es
// ASM-NEXT: popw %ds
// ASM-NEXT: popw %bp
// ASM-NEXT: popw %bp
// ASM: cld
// ASM: retw
// Variable inputs spilled from LLVM values remain SS-relative. BP is read last
// because it may also hold the frame base for the spills.
// ASM-LABEL: ss_frame:
// ASM: #APP
// ASM: movw %ss:{{.*}}(%bp), %ax
// ASM: movw %ss:{{.*}}(%bp), %ax
// ASM: movw %ss:{{.*}}(%bp), %bx
// ASM: movw %ss:{{.*}}(%bp), %si
// ASM-NEXT: movw %ss:{{.*}}(%bp), %bp
// ASM-NEXT: int $21
// ASM: popw %ss:6(%si)
// ASM-NEXT: movw %ax, %si
// ASM-NEXT: popw %ax
// ASM-NEXT: popw %es
// ASM-NEXT: popw %ds
// ASM-NEXT: popw %bp
// ASM-NEXT: popw %bp
