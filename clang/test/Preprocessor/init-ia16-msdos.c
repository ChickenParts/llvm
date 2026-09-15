// RUN: %clang_cc1 -triple ia16-pc-msdos -E -dM %s | FileCheck %s --check-prefix=DOS
// RUN: %clang_cc1 -triple ia16-unknown-msdos -E -dM %s | FileCheck %s --check-prefix=DOS
// RUN: %clang_cc1 -triple ia16-pc-msdos -std=c23 -ffreestanding -E -dM %s | FileCheck %s --check-prefix=DOS
// RUN: %clang_cc1 -triple ia16-none-elf -E -dM %s | FileCheck %s --check-prefix=NONDOS --implicit-check-not=__MSDOS__
// RUN: %clang_cc1 -triple ia16-pc-elks -E -dM %s | FileCheck %s --check-prefix=NONDOS --implicit-check-not=__MSDOS__

// The target OS, rather than IA16 itself or the vendor, selects DOS headers.
// DOS-DAG: #define __IA16__ 1
// DOS-DAG: #define __MSDOS__ 1
// NONDOS: #define __IA16__ 1
