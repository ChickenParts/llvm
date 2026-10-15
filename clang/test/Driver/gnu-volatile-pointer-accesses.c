// RUN: %clang -fgnu-volatile-pointer-accesses -x c -c %s -### 2>&1 | FileCheck %s --check-prefix=ENABLED
// RUN: %clang -fgnu-volatile-pointer-accesses -x objective-c -c %s -### 2>&1 | FileCheck %s --check-prefix=ENABLED
// RUN: %clang -fgnu-volatile-pointer-accesses -fno-gnu-volatile-pointer-accesses -x c -c %s -### 2>&1 | FileCheck %s --check-prefix=DISABLED
// RUN: %clang -fno-gnu-volatile-pointer-accesses -fgnu-volatile-pointer-accesses -x c -c %s -### 2>&1 | FileCheck %s --check-prefix=ENABLED
// RUN: not %clang -fgnu-volatile-pointer-accesses -x c++ -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CXX
// RUN: not %clang -fgnu-volatile-pointer-accesses -x objective-c++ -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=OBJCXX
// RUN: not %clang -fgnu-volatile-pointer-accesses -x cl -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=OPENCL

// ENABLED: "-fgnu-volatile-pointer-accesses"
// ENABLED-NOT: "-fno-gnu-volatile-pointer-accesses"
// DISABLED-NOT: "-fgnu-volatile-pointer-accesses"
// CXX: error: unsupported option '-fgnu-volatile-pointer-accesses' for language mode 'C++'
// OBJCXX: error: unsupported option '-fgnu-volatile-pointer-accesses' for language mode 'Objective-C++'
// OPENCL: error: unsupported option '-fgnu-volatile-pointer-accesses' for language mode 'OpenCL'

int driver_option_test;
