// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=I8086 \
// RUN:     --implicit-check-not=__i386__ \
// RUN:     --implicit-check-not=__SEG_FS \
// RUN:     --implicit-check-not=__SEG_GS \
// RUN:     --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80186 -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=PRE386-LATER \
// RUN:     --implicit-check-not=__8086__ \
// RUN:     --implicit-check-not=__i386__ \
// RUN:     --implicit-check-not=__SEG_FS \
// RUN:     --implicit-check-not=__SEG_GS \
// RUN:     --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80286 -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=PRE386-LATER \
// RUN:     --implicit-check-not=__8086__ \
// RUN:     --implicit-check-not=__i386__ \
// RUN:     --implicit-check-not=__SEG_FS \
// RUN:     --implicit-check-not=__SEG_GS \
// RUN:     --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu v20 -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=PRE386-LATER \
// RUN:     --implicit-check-not=__8086__ \
// RUN:     --implicit-check-not=__i386__ \
// RUN:     --implicit-check-not=__SEG_FS \
// RUN:     --implicit-check-not=__SEG_GS \
// RUN:     --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu v30 -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=PRE386-LATER \
// RUN:     --implicit-check-not=__8086__ \
// RUN:     --implicit-check-not=__i386__ \
// RUN:     --implicit-check-not=__SEG_FS \
// RUN:     --implicit-check-not=__SEG_GS \
// RUN:     --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80386 -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=I386 \
// RUN:     --implicit-check-not=__8086__ \
// RUN:     --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80486 -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=I486 \
// RUN:     --implicit-check-not=__8086__ \
// RUN:     --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP_4 \
// RUN:     --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP_8
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu pentium_mmx -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=PMMX \
// RUN:     --implicit-check-not=__8086__ \
// RUN:     --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP_4 \
// RUN:     --implicit-check-not=__GCC_HAVE_SYNC_COMPARE_AND_SWAP_8

// A value of 1 is the standard C/C++ "sometimes lock-free" contract.  The
// target still folds __atomic_always_lock_free false before 80486; a runtime
// may provide a lock-free implementation on a later processor.
// I8086-DAG: #define __8086__ 1
// I8086-DAG: #define __CLANG_ATOMIC_CHAR_LOCK_FREE 1
// I8086-DAG: #define __CLANG_ATOMIC_SHORT_LOCK_FREE 1
// I8086-DAG: #define __CLANG_ATOMIC_INT_LOCK_FREE 1
// I8086-DAG: #define __CLANG_ATOMIC_POINTER_LOCK_FREE 1

// PRE386-LATER-DAG: #define __ia16__ 1
// PRE386-LATER-DAG: #define __IA16__ 1
// PRE386-LATER-DAG: #define __CLANG_ATOMIC_CHAR_LOCK_FREE 1
// PRE386-LATER-DAG: #define __CLANG_ATOMIC_SHORT_LOCK_FREE 1
// PRE386-LATER-DAG: #define __CLANG_ATOMIC_INT_LOCK_FREE 1
// PRE386-LATER-DAG: #define __CLANG_ATOMIC_POINTER_LOCK_FREE 1

// I386-DAG: #define __i386__ 1
// I386-DAG: #define __SEG_FS 1
// I386-DAG: #define __SEG_GS 1
// I386-DAG: #define __CLANG_ATOMIC_CHAR_LOCK_FREE 1
// I386-DAG: #define __CLANG_ATOMIC_SHORT_LOCK_FREE 1
// I386-DAG: #define __CLANG_ATOMIC_INT_LOCK_FREE 1
// I386-DAG: #define __CLANG_ATOMIC_POINTER_LOCK_FREE 1

// I486-DAG: #define __i486__ 1
// I486-DAG: #define __CLANG_ATOMIC_CHAR_LOCK_FREE 2
// I486-DAG: #define __CLANG_ATOMIC_SHORT_LOCK_FREE 2
// I486-DAG: #define __CLANG_ATOMIC_INT_LOCK_FREE 2
// I486-DAG: #define __CLANG_ATOMIC_POINTER_LOCK_FREE 2
// I486-DAG: #define __GCC_HAVE_SYNC_COMPARE_AND_SWAP_1 1
// I486-DAG: #define __GCC_HAVE_SYNC_COMPARE_AND_SWAP_2 1

// PMMX-DAG: #define __pentium_mmx__ 1
// PMMX-DAG: #define __MMX__ 1
// PMMX-DAG: #define __CLANG_ATOMIC_CHAR_LOCK_FREE 2
// PMMX-DAG: #define __CLANG_ATOMIC_SHORT_LOCK_FREE 2
// PMMX-DAG: #define __CLANG_ATOMIC_INT_LOCK_FREE 2
// PMMX-DAG: #define __CLANG_ATOMIC_POINTER_LOCK_FREE 2
// PMMX-DAG: #define __GCC_HAVE_SYNC_COMPARE_AND_SWAP_1 1
// PMMX-DAG: #define __GCC_HAVE_SYNC_COMPARE_AND_SWAP_2 1
