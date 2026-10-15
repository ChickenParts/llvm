// RUN: %clang -fkeep-static-functions -x c -c %s -### 2>&1 | FileCheck %s --check-prefix=KEEP
// RUN: %clang -fkeep-static-functions -x objective-c -c %s -### 2>&1 | FileCheck %s --check-prefix=KEEP
// RUN: %clang -fkeep-static-functions -fno-keep-static-functions -x c -c %s -### 2>&1 | FileCheck %s --check-prefix=NO-KEEP
// RUN: %clang -fno-keep-static-functions -fkeep-static-functions -x c -c %s -### 2>&1 | FileCheck %s --check-prefix=KEEP
// RUN: not %clang -fkeep-static-functions -x c++ -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CXX
// RUN: not %clang -fkeep-static-functions -x objective-c++ -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=OBJCXX
// RUN: not %clang -fkeep-static-functions -x cl -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=OPENCL

// KEEP: "-fkeep-static-functions"
// KEEP-NOT: "-fno-keep-static-functions"
// NO-KEEP-NOT: "-fkeep-static-functions"
// CXX: error: unsupported option '-fkeep-static-functions' for language mode 'C++'
// OBJCXX: error: unsupported option '-fkeep-static-functions' for language mode 'Objective-C++'
// OPENCL: error: unsupported option '-fkeep-static-functions' for language mode 'OpenCL'
