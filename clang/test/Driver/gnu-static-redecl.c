// RUN: %clang -### -std=gnu89 -fgnu-static-redecl -c %s 2>&1 | FileCheck %s --check-prefix=ENABLE
// RUN: %clang -### -std=gnu89 -fgnu-static-redecl -fno-gnu-static-redecl -c %s 2>&1 | FileCheck %s --check-prefix=DISABLE
// RUN: %clang -std=gnu89 -fgnu-static-redecl -fsyntax-only %s
// RUN: not %clang -x c++ -std=c++98 -fgnu-static-redecl -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CXX

int driver_target(void);
static int driver_target(void) { return 1; }

// ENABLE: "-fgnu-static-redecl"
// DISABLE: "-fno-gnu-static-redecl"
// DISABLE-NOT: "-fgnu-static-redecl"
// CXX: error: invalid argument '-fgnu-static-redecl' only allowed with 'C or Objective-C'
