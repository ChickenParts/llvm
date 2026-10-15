// RUN: %clang -### -std=gnu89 -fgnu-incomplete-extern-arrays -c %s 2>&1 | FileCheck %s --check-prefix=ENABLE
// RUN: %clang -### -std=gnu89 -fgnu-incomplete-extern-arrays -fno-gnu-incomplete-extern-arrays -c %s 2>&1 | FileCheck %s --check-prefix=DISABLE
// RUN: %clang -### -std=gnu89 -fno-gnu-incomplete-extern-arrays -fgnu-incomplete-extern-arrays -c %s 2>&1 | FileCheck %s --check-prefix=ENABLE-LAST
// RUN: %clang -x c -std=gnu89 -fgnu-incomplete-extern-arrays -fsyntax-only %s
// RUN: %clang -x objective-c -std=gnu89 -fgnu-incomplete-extern-arrays -fsyntax-only %s
// RUN: %clang -x c++ -std=c++98 -fsyntax-only %s
// RUN: not %clang -x c++ -std=c++98 -fgnu-incomplete-extern-arrays -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CXX
// RUN: not %clang -x objective-c++ -std=c++98 -fgnu-incomplete-extern-arrays -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CXX

struct DriverIncomplete;
extern struct DriverIncomplete driver_items[];

// ENABLE: "-fgnu-incomplete-extern-arrays"
// DISABLE-NOT: "-fgnu-incomplete-extern-arrays"
// ENABLE-LAST: "-fgnu-incomplete-extern-arrays"
// CXX: error: invalid argument '-fgnu-incomplete-extern-arrays' only allowed with 'C or Objective-C'
