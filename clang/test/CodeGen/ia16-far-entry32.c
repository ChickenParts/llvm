// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 -mmemory-model=small -std=c23 \
// RUN:   -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny -std=c23 \
// RUN:   -ffreestanding -fno-stack-protector -fno-asynchronous-unwind-tables \
// RUN:   -O2 -mllvm -verify-machineinstrs -S -o - %s | FileCheck %s --check-prefix=ASM
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -target-feature +isa-386 \
// RUN:   -mmemory-model=tiny -std=c23 -O2 -mllvm -verify-machineinstrs \
// RUN:   -S -o - %s | FileCheck %s --check-prefix=ASM

#include <ia16intrin.h>

extern unsigned char __far_entry_stack_top[] __attribute__((aligned(2)));

// IR-LABEL: define dso_local void @foreign_entry(ptr addrspace(2) noundef %state)
// IR-SAME: #[[ENTRY_ATTR:[0-9]+]]
// IR-LABEL: define internal void @local_entry(ptr addrspace(2) noundef %state)
// IR-SAME: #[[ENTRY_ATTR]]
// IR-DAG: attributes #[[ENTRY_ATTR]] = {{.*}}noipa{{.*}}noinline{{.*}}"disable-tail-calls"="true"{{.*}}"ia16-far-entry32-stack-top"="__far_entry_stack_top"
// ASM-LABEL: foreign_entry:
// ASM: movw $__far_entry_stack_top, %di
// ASM: orw $1, %ax
// ASM: lretw
// ASM-LABEL: local_entry:
// ASM: movw $__far_entry_stack_top, %di
// ASM: lretw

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
