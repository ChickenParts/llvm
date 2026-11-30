// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -O2 -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -finstrument-functions -stack-protector 2 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=SAFE

#include <x86interruptintrin.h>

extern unsigned char monitor_stack_top[] __attribute__((aligned(16)));

// CHECK-DAG: @llvm.compiler.used = appending global [1 x ptr] [ptr @monitor_gate]
// CHECK-LABEL: define dso_local void @monitor_gate(ptr noundef %state)
// CHECK-SAME: #[[ATTR:[0-9]+]]
// CHECK: attributes #[[ATTR]] = {{{.*}}noipa{{.*}}noinline{{.*}}"disable-tail-calls"="true"{{.*}}"x86-owned-interrupt32-data-selector"="32"{{.*}}"x86-owned-interrupt32-stack-selector"="40"{{.*}}"x86-owned-interrupt32-stack-top"="monitor_stack_top"{{.*}}}
// SAFE-NOT: @__cyg_profile_func_enter
// SAFE-NOT: @__cyg_profile_func_exit
// SAFE-NOT: @__stack_chk_fail
// SAFE-LABEL: define dso_local void @monitor_gate(
// SAFE-NOT: @__cyg_profile_func_enter
// SAFE-NOT: @__cyg_profile_func_exit
// SAFE-NOT: @__stack_chk_fail
// SAFE: ret void
// SAFE-NOT: @__cyg_profile_func_exit
// SAFE-NOT: @__stack_chk_fail
[[clang::x86_owned_interrupt32(monitor_stack_top, 32, 40)]]
void monitor_gate(x86_owned_interrupt32_state_t *state) {
  state->eax = 0;
}
