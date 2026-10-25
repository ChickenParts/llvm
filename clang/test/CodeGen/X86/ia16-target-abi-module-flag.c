// Ensure Clang keeps the IA-16 memory model in bitcode for LTO's backend.
//
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -flto -emit-llvm -o - %s | FileCheck %s --check-prefix=SMALL
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=tiny -flto -emit-llvm -o - %s | FileCheck %s --check-prefix=TINY
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -flto=thin -emit-llvm -o - %s | FileCheck %s --check-prefix=SMALL
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=tiny -flto=thin -emit-llvm -o - %s | FileCheck %s --check-prefix=TINY
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=compact -flto -emit-llvm -o - %s | FileCheck %s --check-prefix=COMPACT
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=large -flto -emit-llvm -o - %s | FileCheck %s --check-prefix=LARGE

// SMALL: !{i32 1, !"target-abi", !"small"}
// TINY: !{i32 1, !"target-abi", !"tiny"}
// COMPACT: target datalayout = "{{.*}}p:32:16{{.*}}"
// COMPACT: !{i32 1, !"target-abi", !"compact"}
// LARGE: target datalayout = "{{.*}}p:32:16{{.*}}"
// LARGE: !{i32 1, !"target-abi", !"large"}

int memory_model_anchor;
