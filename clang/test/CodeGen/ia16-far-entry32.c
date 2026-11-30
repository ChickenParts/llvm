// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 -mmemory-model=small -std=c23 \
// RUN:   -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR

#include <ia16intrin.h>

extern unsigned char __far_entry_stack_top[] __attribute__((aligned(2)));

// IR-LABEL: define dso_local void @foreign_entry(ptr addrspace(2) noundef %state)
// IR-SAME: #[[ENTRY_ATTR:[0-9]+]]
// IR-LABEL: define internal void @local_entry(ptr addrspace(2) noundef %state)
// IR-SAME: #[[ENTRY_ATTR]]
// IR-DAG: attributes #[[ENTRY_ATTR]] = {{.*}}noinline{{.*}}noipa{{.*}}"disable-tail-calls"="true"{{.*}}"ia16-far-entry32-stack-top"="__far_entry_stack_top"

[[clang::ia16_far_entry32(__far_entry_stack_top)]]
void foreign_entry(ia16_far_entry32_state_ptr_t state) {
  (void)state;
  return;
}

[[clang::ia16_far_entry32(__far_entry_stack_top)]]
static void local_entry(ia16_far_entry32_state_ptr_t state) {
  (void)state;
  return;
}
