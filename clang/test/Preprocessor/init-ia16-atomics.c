// RUN: %clang_cc1 -triple ia16-none-elf -E -dM %s | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -E -dM %s | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu v20 -E -dM %s | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu v30 -E -dM %s | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80186 -E -dM %s | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80286 -E -dM %s | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80386 -E -dM %s | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80486 -E -dM %s | FileCheck %s --check-prefix=I486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu pentium -E -dM %s | FileCheck %s --check-prefix=I486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu pentium-mmx -E -dM %s | FileCheck %s --check-prefix=I486

// A value of 1 means the operation may be supplied by a target runtime or
// future processor but is not guaranteed lock-free by this compilation target.
// A value of 2 means Clang will always inline a lock-free implementation.

// PRE486-DAG: #define __CLANG_ATOMIC_CHAR_LOCK_FREE 1
// PRE486-DAG: #define __CLANG_ATOMIC_SHORT_LOCK_FREE 1
// PRE486-DAG: #define __CLANG_ATOMIC_INT_LOCK_FREE 1
// PRE486-DAG: #define __CLANG_ATOMIC_LONG_LOCK_FREE 1
// PRE486-DAG: #define __CLANG_ATOMIC_POINTER_LOCK_FREE 1
// PRE486-DAG: #define __GCC_ATOMIC_CHAR_LOCK_FREE 1
// PRE486-DAG: #define __GCC_ATOMIC_SHORT_LOCK_FREE 1
// PRE486-DAG: #define __GCC_ATOMIC_INT_LOCK_FREE 1
// PRE486-DAG: #define __GCC_ATOMIC_LONG_LOCK_FREE 1
// PRE486-DAG: #define __GCC_ATOMIC_POINTER_LOCK_FREE 1

// I486-DAG: #define __CLANG_ATOMIC_CHAR_LOCK_FREE 2
// I486-DAG: #define __CLANG_ATOMIC_SHORT_LOCK_FREE 2
// I486-DAG: #define __CLANG_ATOMIC_INT_LOCK_FREE 2
// I486-DAG: #define __CLANG_ATOMIC_LONG_LOCK_FREE 1
// I486-DAG: #define __CLANG_ATOMIC_POINTER_LOCK_FREE 2
// I486-DAG: #define __GCC_ATOMIC_CHAR_LOCK_FREE 2
// I486-DAG: #define __GCC_ATOMIC_SHORT_LOCK_FREE 2
// I486-DAG: #define __GCC_ATOMIC_INT_LOCK_FREE 2
// I486-DAG: #define __GCC_ATOMIC_LONG_LOCK_FREE 1
// I486-DAG: #define __GCC_ATOMIC_POINTER_LOCK_FREE 2
