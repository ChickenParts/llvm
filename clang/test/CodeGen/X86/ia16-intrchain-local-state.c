// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -Werror -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR --implicit-check-not=' asm '
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -Werror -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=FAR --implicit-check-not=' asm '
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -Werror -O0 -S %s -o - | FileCheck %s --check-prefix=ASM --implicit-check-not=#APP
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=large -std=gnu23 -Werror -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=LARGE --implicit-check-not=' asm '
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=compact -std=gnu23 -Werror -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=COMPACT --implicit-check-not=' asm '
#include <ia16intrin.h>

typedef __ia16_regs __attribute__((address_space(3))) *far_regs_ptr;
typedef __ia16_regs __attribute__((address_space(2))) *ss_regs_t;
typedef struct opaque_regs __attribute__((address_space(2))) *opaque_ss_regs_t;

struct guarded_regs {
  __ia16_regs regs;
  volatile unsigned short canary;
};

struct exact_regs_wrapper {
  __ia16_regs regs;
};

static __ia16_regs global_regs;
static volatile unsigned short observed;

void local_exact(void) {
  __ia16_regs regs = {0x1111, 0x2222, 0x3333, 0x4444, 0x5555,
                      0x6666, 0x7777, 0x8888, 0x9999, 0x0202};
  ia16_intrchain(0xf0001234UL, &regs);
  observed = regs.ax;
}

// An AS2 parameter already names the caller's SS frame. Stage only the
// separate far target address; do not copy the register image in and out.
void ss_argument(ss_regs_t regs) {
  ia16_intrchain(0xf0001234UL, regs);
}

void opaque_ss_argument(opaque_ss_regs_t regs) {
  ia16_intrchain(0xf0001234UL, regs);
}

void near_far_near_direct(void) {
  __ia16_regs regs = {0};
  ia16_intrchain(0xf0001234UL,
                 (__ia16_regs *)(far_regs_ptr)&regs);
}

void member_with_canary(struct guarded_regs *box) {
  box->canary = 0x5aa5;
  ia16_intrchain(0xf0001234UL, &box->regs);
  observed = box->canary;
}

void local_member_canary(void) {
  struct guarded_regs box = {{0}, 0};
  box.canary = 0x5aa5;
  ia16_intrchain(0xf0001234UL, &box.regs);
  observed = box.canary;
}

void local_zero_gep(void) {
  struct exact_regs_wrapper box = {{0}};
  ia16_intrchain(0xf0001234UL, &box.regs);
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
// IR: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 0, i8 19, i8 2)

// An explicit SS frame argument is also usable in place. Unknown/generic
// pointers below keep their independent staging image.
// IR-LABEL: define dso_local void @ss_argument(
// IR: alloca [2 x i16], align 2, addrspace(2)
// IR-NOT: alloca [12 x i16]
// IR: ptrtoint ptr addrspace(2) {{.*}} to i16
// IR: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 0, i8 19, i8 2)
// IR-NOT: load i16, ptr addrspace(2)
// IR-NOT: store i16

// A void-pointer builtin can receive an incomplete SS pointee. Without a
// complete, aligned register-frame type, retain the bounded private image.
// IR-LABEL: define dso_local void @opaque_ss_argument(
// IR: alloca [12 x i16], align 2, addrspace(2)
// IR: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 0, i8 3, i8 2)

// A pointer explicitly converted through the far address space is no longer
// proven to identify the same SS object: the cast synthesizes DS:offset.
// Keep the generic copy-in/copy-out path for this near-far-near chain.
// FAR-LABEL: define dso_local void @near_far_near_direct()
// FAR-NOT: define dso_local void @member_with_canary(
// FAR: alloca [12 x i16], align 2, addrspace(2)
// FAR: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 0, i8 3, i8 2)

// A pointer to a member is a GEP, so it keeps the bounded generic staging and
// cannot use adjacent wrapper storage as target scratch. The volatile canary
// makes both sides of the call observable.
// IR-LABEL: define dso_local void @member_with_canary(
// IR: alloca [12 x i16], align 2, addrspace(2)
// IR: store volatile i16 23205
// IR: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 0, i8 3, i8 2)
// IR: load volatile i16

// A stack object with a trailing canary uses the generic path as well.
// IR-LABEL: define dso_local void @local_member_canary()
// IR: alloca %struct.guarded_regs, align 2, addrspace(2)
// IR: alloca [12 x i16], align 2, addrspace(2)
// IR: store volatile i16 23205
// IR: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 0, i8 3, i8 2)
// IR: load volatile i16

// Even an all-zero first-member GEP from a 20-byte local wrapper is rejected.
// IR-LABEL: define dso_local void @local_zero_gep()
// IR: alloca %struct.exact_regs_wrapper, align 2, addrspace(2)
// IR: alloca [12 x i16], align 2, addrspace(2)
// IR: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 0, i8 3, i8 2)

// Global and caller-provided pointers also retain the generic path.
// IR-LABEL: define dso_local void @global_state()
// IR: alloca [12 x i16], align 2, addrspace(2)
// IR: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 0, i8 3, i8 2)
// IR-LABEL: define dso_local void @unknown_state(
// IR: alloca [12 x i16], align 2, addrspace(2)
// IR: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 0, i8 3, i8 2)

// The direct path remains entirely 8086-compatible.
// ASM-LABEL: local_exact:
// ASM: pushw %ss:2(%bx)
// ASM-NEXT: pushw %ss:{{(0)?}}(%bx)
// ASM: movw $10, %cx
// ASM-NEXT: rep
// ASM-NOT: movl
// ASM-NOT: pushl

// ASM-LABEL: ss_argument:
// ASM: pushw %ss:2(%bx)
// ASM-NEXT: pushw %ss:{{(0)?}}(%bx)
// ASM: movw $10, %cx
// ASM-NEXT: rep
// ASM-NOT: movl
// ASM-NOT: pushl

// Even a large-model pointer argument cannot be mistaken for a local SS image.
// A local's implicit pointer conversion in large/compact models also passes
// through a non-near address space and must retain generic staging.
// LARGE-LABEL: define dso_local void @local_exact()
// LARGE-NOT: define dso_local void @near_far_near_direct()
// LARGE: alloca [12 x i16], align 2, addrspace(2)
// LARGE: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 0, i8 3, i8 2)
// LARGE-LABEL: define dso_local void @unknown_state(
// LARGE: alloca [12 x i16], align 2, addrspace(2)
// LARGE: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 0, i8 3, i8 2)
// COMPACT-LABEL: define dso_local void @local_exact()
// COMPACT-NOT: define dso_local void @near_far_near_direct()
// COMPACT: alloca [12 x i16], align 2, addrspace(2)
// COMPACT: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 0, i8 3, i8 2)
