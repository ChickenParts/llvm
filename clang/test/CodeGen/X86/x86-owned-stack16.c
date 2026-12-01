// RUN: %clang_cc1 -triple i386-unknown-none-elf -std=c23 -ffreestanding -Werror=unknown-attributes -emit-llvm -o - %s | FileCheck %s
#include <x86interruptintrin.h>
extern unsigned char stack_top[] __attribute__((aligned(16)));
[[clang::x86_owned_interrupt32_stack16(stack_top, 32, 40)]]
void int_gate(x86_owned_interrupt32_state_t *s) { s->eax = 42; }
[[clang::x86_owned_exception32_stack16(stack_top, 32, 40)]]
void fault_gate(x86_owned_exception32_state_t *s, unsigned e) { s->eax = e; }
// CHECK: define{{.*}} @int_gate({{.*}} #[[INT:[0-9]+]]
// CHECK: define{{.*}} @fault_gate({{.*}} #[[EXC:[0-9]+]]
// CHECK: attributes #[[INT]] = {{.*}}"x86-owned-interrupt32-stack16"
// CHECK: attributes #[[EXC]] = {{.*}}"x86-owned-exception32-stack16"
