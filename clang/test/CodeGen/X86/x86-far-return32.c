// REQUIRES: x86-registered-target
// RUN: %clang -target i386-unknown-none-elf -std=c23 -ffreestanding \
// RUN:   -fno-stack-protector -fno-asynchronous-unwind-tables -O0 -S \
// RUN:   -o - %s | FileCheck %s --check-prefix=ASM
// RUN: %clang -target i386-unknown-none-elf -std=c23 -ffreestanding \
// RUN:   -fno-stack-protector -fno-asynchronous-unwind-tables -Oz -S \
// RUN:   -o - %s | FileCheck %s --check-prefix=ASM
// RUN: not %clang -target i386-unknown-none-elf -std=c23 -ffreestanding \
// RUN:   -funwind-tables -S -o /dev/null %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=UNWIND
// RUN: %clang_cc1 -triple i386-unknown-none-elf -std=c23 -ffreestanding \
// RUN:   -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=IR

[[clang::x86_far_return32]] void state_noop(void) {}

void *state_noop_address = (void *)&state_noop;

// ASM-LABEL: state_noop:
// ASM-NOT: {{^[ \t]+[a-z][a-z0-9]*[ \t]}}
// ASM: lretl
// ASM-NOT: {{^[ \t]+[a-z][a-z0-9]*[ \t]}}
// UNWIND: error: x86 far-return function requires unwind tables disabled
// IR: @state_noop_address = global ptr @state_noop
// IR-LABEL: define dso_local void @state_noop()
// IR-SAME: #[[ATTR:[0-9]+]]
// IR-DAG: attributes #[[ATTR]] = { {{.*}}naked {{.*}}"x86-far-return32" }
