// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -Werror -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -Werror -O0 -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=large -std=gnu23 -Werror -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=LARGE
#include <ia16intrin.h>

struct guarded_regs {
  __ia16_regs regs;
  volatile unsigned short canary;
};

static __ia16_regs global_regs;
static volatile unsigned short observed;

void local_exact(void) {
  __ia16_regs regs = {0x1111, 0x2222, 0x3333, 0x4444, 0x5555,
                      0x6666, 0x7777, 0x8888, 0x9999, 0x0202};
  ia16_intrchain(0xf0001234UL, &regs);
  observed = regs.ax;
}

void member_with_canary(struct guarded_regs *box) {
  box->canary = 0x5aa5;
  ia16_intrchain(0xf0001234UL, &box->regs);
  observed = box->canary;
}

void global_state(void) { ia16_intrchain(0xf0001234UL, &global_regs); }

void unknown_state(__ia16_regs *regs) {
  ia16_intrchain(0xf0001234UL, regs);
}

// The exact local object is the SS image itself. Its 20-byte bound is exact;
// target offset/segment words live in a disjoint 4-byte SS alloca.
// IR-LABEL: define dso_local void @local_exact()
// IR: alloca %struct.__ia16_regs, align 2, addrspace(2)
// IR: alloca [2 x i16], align 2, addrspace(2)
// IR-NOT: alloca [12 x i16]
// IR: asm sideeffect
// IR-SAME: pushw %ss:2(%bx)
// IR-SAME: pushw %ss:0(%bx)
// IR-SAME: {si},{bx},~{memory}

// A pointer to a member is a GEP, so it keeps the bounded generic staging and
// cannot use adjacent wrapper storage as target scratch. The volatile canary
// makes both sides of the call observable.
// IR-LABEL: define dso_local void @member_with_canary(
// IR: alloca [12 x i16], align 2, addrspace(2)
// IR: store volatile i16 23205
// IR: asm sideeffect
// IR-SAME: pushw %ss:22(%si)
// IR-SAME: pushw %ss:20(%si)
// IR-SAME: {si},~{memory}
// IR: load volatile i16

// Global and caller-provided pointers also retain the generic path.
// IR-LABEL: define dso_local void @global_state()
// IR: alloca [12 x i16], align 2, addrspace(2)
// IR: asm sideeffect
// IR-SAME: {si},~{memory}
// IR-LABEL: define dso_local void @unknown_state(
// IR: alloca [12 x i16], align 2, addrspace(2)
// IR: asm sideeffect
// IR-SAME: {si},~{memory}

// The direct path remains entirely 8086-compatible.
// ASM-LABEL: local_exact:
// ASM: pushw %ss:2(%bx)
// ASM-NEXT: pushw %ss:0(%bx)
// ASM: movw $10, %cx
// ASM-NEXT: rep
// ASM-NOT: movl
// ASM-NOT: pushl

// Even a large-model pointer argument cannot be mistaken for a local SS image.
// LARGE-LABEL: define dso_local void @unknown_state(
// LARGE: alloca [12 x i16], align 2, addrspace(2)
// LARGE: asm sideeffect
// LARGE-SAME: {si},~{memory}
