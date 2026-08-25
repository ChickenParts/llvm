// RUN: %clang_cc1 -triple ia16-none-elf -E -dM -fgnuc-version=4.2.1 %s | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80386 -E -dM -fgnuc-version=4.2.1 %s | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80486 -E -dM -fgnuc-version=4.2.1 %s | FileCheck %s --check-prefix=I486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80586 -E -dM -fgnuc-version=4.2.1 %s | FileCheck %s --check-prefix=I486

// PRE486-DAG: #define __CLANG_ATOMIC_CHAR_LOCK_FREE 0
// PRE486-DAG: #define __CLANG_ATOMIC_INT_LOCK_FREE 0
// PRE486-DAG: #define __CLANG_ATOMIC_POINTER_LOCK_FREE 0
// PRE486-DAG: #define __GCC_ATOMIC_CHAR_LOCK_FREE 0
// PRE486-DAG: #define __GCC_ATOMIC_INT_LOCK_FREE 0
// PRE486-DAG: #define __GCC_ATOMIC_POINTER_LOCK_FREE 0

// I486-DAG: #define __CLANG_ATOMIC_CHAR_LOCK_FREE 2
// I486-DAG: #define __CLANG_ATOMIC_INT_LOCK_FREE 2
// I486-DAG: #define __CLANG_ATOMIC_POINTER_LOCK_FREE 2
// I486-DAG: #define __CLANG_ATOMIC_LONG_LOCK_FREE 0
// I486-DAG: #define __GCC_ATOMIC_CHAR_LOCK_FREE 2
// I486-DAG: #define __GCC_ATOMIC_INT_LOCK_FREE 2
// I486-DAG: #define __GCC_ATOMIC_POINTER_LOCK_FREE 2
// I486-DAG: #define __GCC_ATOMIC_LONG_LOCK_FREE 0
