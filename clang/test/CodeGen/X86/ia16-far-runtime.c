// RUN: %clang -target ia16-none-elf -mmemory-model=small -mia16-far-runtime -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-none-elf -mmemory-model=compact -mia16-far-runtime -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-none-elf -mmemory-model=small -S -emit-llvm %s -o - | FileCheck %s --check-prefix=DEFAULT
// RUN: %clang -target ia16-none-elf -mmemory-model=small -mia16-far-runtime -emit-llvm -c %s -o %t.enabled.bc
// RUN: %clang -target ia16-none-elf -mmemory-model=small -emit-llvm -c %s -o %t.near.bc
// RUN: not llvm-link %t.enabled.bc %t.near.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=CONFLICT

// IR: !{i32 1, !"ia16-far-runtime", i32 1}
// DEFAULT: !{i32 1, !"ia16-far-runtime", i32 0}
// CONFLICT: linking module flags 'ia16-far-runtime': IDs have conflicting values

static int ia16_far_runtime_module_flag(void) { return 0; }
