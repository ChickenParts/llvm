// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -Werror=unknown-attributes -emit-llvm -o - %s | FileCheck %s

#include <x86interruptintrin.h>

extern unsigned char monitor_stack_top[] __attribute__((aligned(16)));

[[clang::x86_owned_interrupt32(monitor_stack_top, 32, 40)]]
void default_gate(x86_owned_interrupt32_state_t *state) {
  state->eflags |= 0x10000u;
}

[[clang::x86_owned_interrupt32_resume_flag,
  clang::x86_owned_interrupt32(monitor_stack_top, 32, 40)]]
void resume_gate(x86_owned_interrupt32_state_t *state) {
  state->eflags |= 0x10000u;
}

// CHECK-LABEL: define dso_local void @default_gate(
// CHECK-SAME: #[[DEFAULT:[0-9]+]]
// CHECK-LABEL: define dso_local void @resume_gate(
// CHECK-SAME: #[[RESUME:[0-9]+]]
// CHECK: attributes #[[DEFAULT]] = {{.*}}"x86-owned-interrupt32-stack-top"="monitor_stack_top"
// CHECK-NOT: "x86-owned-interrupt32-resume-flag"
// CHECK: attributes #[[RESUME]] = {{.*}}"x86-owned-interrupt32-resume-flag"
