// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -O2 -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -finstrument-functions -fstack-protector 2 -O2 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=SAFE

#include <x86interruptintrin.h>

extern unsigned char exception_stack_top[] __attribute__((aligned(16)));

// CHECK-LABEL: define dso_local void @exception_gate(ptr noundef %state, i32 noundef %error_code)
// CHECK-SAME: #[[ATTR:[0-9]+]]
// CHECK: store i32 %error_code, ptr
// CHECK: attributes #[[ATTR]] = {{{.*}}noipa{{.*}}noinline{{.*}}"disable-tail-calls"="true"{{.*}}"x86-owned-exception32-data-selector"="32"{{.*}}"x86-owned-exception32-stack-selector"="40"{{.*}}"x86-owned-exception32-stack-top"="exception_stack_top"{{.*}}}
// SAFE-NOT: @__cyg_profile_func_enter
// SAFE-NOT: @__cyg_profile_func_exit
// SAFE-NOT: @__stack_chk_fail
// SAFE-LABEL: define dso_local void @exception_gate(
// SAFE-NOT: @__cyg_profile_func_enter
// SAFE-NOT: @__cyg_profile_func_exit
// SAFE-NOT: @__stack_chk_fail
// SAFE: ret void
[[clang::x86_owned_exception32(exception_stack_top, 32, 40)]]
void exception_gate(x86_owned_exception32_state_t *state,
                    unsigned int error_code) {
  state->eax = error_code;
  state->eip = error_code;
  state->eflags &= ~1u;
}
