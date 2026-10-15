// RUN: %clang -fgnu-register-asm-outputs -x c -c %s -### 2>&1 | FileCheck %s --check-prefix=ENABLED
// RUN: %clang -fgnu-register-asm-outputs -x objective-c -c %s -### 2>&1 | FileCheck %s --check-prefix=ENABLED
// RUN: %clang -fgnu-register-asm-outputs -fno-gnu-register-asm-outputs -x c -c %s -### 2>&1 | FileCheck %s --check-prefix=DISABLED
// RUN: %clang -fno-gnu-register-asm-outputs -fgnu-register-asm-outputs -x c -c %s -### 2>&1 | FileCheck %s --check-prefix=ENABLED
// RUN: not %clang -fgnu-register-asm-outputs -x c++ -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CXX
// RUN: not %clang -fgnu-register-asm-outputs -x objective-c++ -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=OBJCXX

// ENABLED: "-fgnu-register-asm-outputs"
// ENABLED-NOT: "-fno-gnu-register-asm-outputs"
// DISABLED-NOT: "-fgnu-register-asm-outputs"
// CXX: error: unsupported option '-fgnu-register-asm-outputs' for language mode 'C++'
// OBJCXX: error: unsupported option '-fgnu-register-asm-outputs' for language mode 'Objective-C++'
