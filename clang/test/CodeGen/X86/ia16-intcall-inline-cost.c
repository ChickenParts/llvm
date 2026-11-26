// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -ffunction-sections -fdata-sections -fwatcom-compat -S -emit-llvm %s -o - | FileCheck %s
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Os -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -fno-split-stack -ffunction-sections -fdata-sections -fwatcom-compat -S -emit-llvm %s -o - | FileCheck %s

#include <ia16intrin.h>

typedef ia16_regs_t __attribute__((address_space(2))) *regs_ss_t;

static inline void dos(ia16_regs_t *regs) {
  __ia16_intcall(0x21, (regs_ss_t)regs);
}

void put(unsigned char c) {
  ia16_regs_t regs = {.ax = 0x0200, .dx = c};
  dos(&regs);
}

unsigned short open_ro(unsigned short path) {
  ia16_regs_t regs = {.ax = 0x3d00, .dx = path};
  dos(&regs);
  return regs.ax;
}

void close_h(unsigned short handle) {
  ia16_regs_t regs = {.ax = 0x3e00, .bx = handle};
  dos(&regs);
}

unsigned short drive(void) {
  ia16_regs_t regs = {.ax = 0x1900};
  dos(&regs);
  return regs.ax & 0xff;
}

void setdta(unsigned short offset) {
  ia16_regs_t regs = {.ax = 0x1a00, .dx = offset};
  dos(&regs);
}

static inline void once(ia16_regs_t *regs) {
  __ia16_intcall(0x16, (regs_ss_t)regs);
}

void only_caller(ia16_regs_t *regs) { once(regs); }

static inline __attribute__((always_inline)) void forced(ia16_regs_t *regs) {
  __ia16_intcall(0x10, (regs_ss_t)regs);
}

void force_a(ia16_regs_t *regs) { forced(regs); }
void force_b(ia16_regs_t *regs) { forced(regs); }

// The five callers share one copy of the interrupt template.
// CHECK-LABEL: define {{.*}} @put(
// CHECK: call{{.*}} @dos(
// CHECK-LABEL: define {{.*}} @open_ro(
// CHECK: call{{.*}} @dos(
// CHECK-LABEL: define {{.*}} @close_h(
// CHECK: call{{.*}} @dos(
// CHECK-LABEL: define {{.*}} @drive(
// CHECK: call{{.*}} @dos(
// CHECK-LABEL: define {{.*}} @setdta(
// CHECK: call{{.*}} @dos(

// A single call can still eliminate the out-of-line copy. Explicit inlining
// also remains available when it serves a caller's requirements.
// CHECK-LABEL: define {{.*}} @only_caller(
// CHECK: asm sideeffect {{.*}}int $$22
// CHECK-LABEL: define {{.*}} @force_a(
// CHECK: asm sideeffect {{.*}}int $$16
// CHECK-LABEL: define {{.*}} @force_b(
// CHECK: asm sideeffect {{.*}}int $$16
