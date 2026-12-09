// ChickenOS is not Linux: __chickenos__ and the unix macros, never __linux__ or
// __gnu_linux__, on every port and in both userlands.
// RUN: %clang_cc1 -E -dM -triple i386-unknown-chickenos-mlibc < /dev/null | FileCheck %s
// RUN: %clang_cc1 -E -dM -triple x86_64-unknown-chickenos-mlibc < /dev/null | FileCheck %s
// RUN: %clang_cc1 -E -dM -triple x86_64-unknown-chickenos-gnu < /dev/null | FileCheck %s
// RUN: %clang_cc1 -E -dM -triple aarch64-unknown-chickenos-mlibc < /dev/null | FileCheck %s
// RUN: %clang_cc1 -E -dM -triple arm-unknown-chickenos-mlibc < /dev/null | FileCheck %s
// RUN: %clang_cc1 -E -dM -triple riscv32-unknown-chickenos-mlibc < /dev/null | FileCheck %s
// RUN: %clang_cc1 -E -dM -triple riscv64-unknown-chickenos-mlibc < /dev/null | FileCheck %s
// RUN: %clang_cc1 -E -dM -triple powerpc-unknown-chickenos-mlibc < /dev/null | FileCheck %s
// RUN: %clang_cc1 -E -dM -triple m68k-unknown-chickenos-mlibc < /dev/null | FileCheck %s
// RUN: %clang_cc1 -E -dM -triple vax-unknown-chickenos < /dev/null | FileCheck %s \
// RUN:   --implicit-check-not='#define __linux' --implicit-check-not='#define __gnu_linux__'

// CHECK-NOT: #define __linux
// CHECK-NOT: #define __gnu_linux__
// CHECK: #define __WINT_TYPE__ unsigned int
// CHECK: #define __WINT_UNSIGNED__ 1
// CHECK: #define __chickenos__ 1
// CHECK-NOT: #define __linux
// CHECK: #define __unix__ 1
// CHECK-NOT: #define __linux

// ChickenOS on ARM is always EABI (AAPCS), with or without an environment.
// RUN: %clang_cc1 -E -dM -triple arm-unknown-chickenos < /dev/null | FileCheck -check-prefix ARM-EABI %s
// RUN: %clang_cc1 -E -dM -triple arm-unknown-chickenos-mlibc < /dev/null | FileCheck -check-prefix ARM-EABI %s
// RUN: %clang_cc1 -E -dM -triple arm-unknown-chickenos-gnu < /dev/null | FileCheck -check-prefix ARM-EABI %s
// ARM-EABI: #define __ARM_EABI__ 1
// ARM-EABI: #define __ARM_PCS 1
