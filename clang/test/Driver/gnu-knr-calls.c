// RUN: %clang -### -std=gnu89 -fgnu-knr-calls -c %s 2>&1 | FileCheck %s --check-prefix=ENABLE
// RUN: %clang -### -std=gnu89 -fgnu-knr-calls -fno-gnu-knr-calls -c %s 2>&1 | FileCheck %s --check-prefix=DISABLE
// RUN: %clang -### -std=gnu89 -fno-gnu-knr-calls -fgnu-knr-calls -c %s 2>&1 | FileCheck %s --check-prefix=ENABLE-LAST
// RUN: %clang -### -std=gnu89 -fno-gnu-knr-calls -fgnu-knr-calls -fno-gnu-knr-calls -c %s 2>&1 | FileCheck %s --check-prefix=DISABLE-LAST
// RUN: %clang -x c -std=gnu89 -fgnu-knr-calls -fsyntax-only %s
// RUN: %clang -x objective-c -std=gnu89 -fgnu-knr-calls -fsyntax-only %s
// RUN: %clang -x c++ -std=c++98 -fsyntax-only %s
// RUN: not %clang -x c++ -std=c++98 -fgnu-knr-calls -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CXX
// RUN: not %clang -x objective-c++ -std=c++98 -fgnu-knr-calls -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CXX

int driver_test(void) { return 0; }

// ENABLE: "-fgnu-knr-calls"
// DISABLE-NOT: "-fgnu-knr-calls"
// ENABLE-LAST: "-fgnu-knr-calls"
// DISABLE-LAST-NOT: "-fgnu-knr-calls"
// CXX: error: invalid argument '-fgnu-knr-calls' only allowed with 'C or Objective-C'
