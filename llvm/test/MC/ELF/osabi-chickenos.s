// An object for ChickenOS carries ELFOSABI_CHICKENOS (42).
// RUN: llvm-mc -filetype=obj -triple x86_64-unknown-chickenos-mlibc %s -o - | llvm-readobj -h - | FileCheck %s
// RUN: llvm-mc -filetype=obj -triple riscv64-unknown-chickenos-mlibc %s -o - | llvm-readobj -h - | FileCheck %s
// CHECK: OS/ABI: {{.*}}0x2A
