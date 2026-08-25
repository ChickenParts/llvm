// RUN: %clang_cc1 -triple ia16-none-elf -fgnuc-version=4.2.1 -E -dM < /dev/null \
// RUN:   | FileCheck %s --check-prefix=PRE486 \
// RUN:       --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP_
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80386 \
// RUN:   -fgnuc-version=4.2.1 -E -dM < /dev/null \
// RUN:   | FileCheck %s --check-prefix=PRE486 \
// RUN:       --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP_
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 \
// RUN:   -fgnuc-version=4.2.1 -E -dM < /dev/null \
// RUN:   | FileCheck %s --check-prefix=PRE486 \
// RUN:       --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP_
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80486 \
// RUN:   -fgnuc-version=4.2.1 -E -dM < /dev/null \
// RUN:   | FileCheck %s --check-prefix=I486 \
// RUN:       --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP_4 \
// RUN:       --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP_8 \
// RUN:       --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP_16
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu pentium-mmx \
// RUN:   -fgnuc-version=4.2.1 -E -dM < /dev/null \
// RUN:   | FileCheck %s --check-prefix=I486 \
// RUN:       --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP_4 \
// RUN:       --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP_8 \
// RUN:       --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP_16
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu pentium_mmx \
// RUN:   -fgnuc-version=4.2.1 -E -dM < /dev/null \
// RUN:   | FileCheck %s --check-prefix=I486 \
// RUN:       --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP_4 \
// RUN:       --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP_8 \
// RUN:       --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP_16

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
// I486-DAG: #define __GCC_HAVE_SYNC_COMPARE_AND_SWAP_1 1
// I486-DAG: #define __GCC_HAVE_SYNC_COMPARE_AND_SWAP_2 1
