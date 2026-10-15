// RUN: %clang -### -std=gnu89 -fgnu-block-scope-static-function-decl -c %s 2>&1 | FileCheck %s --check-prefix=ENABLE
// RUN: %clang -### -std=gnu89 -fgnu-block-scope-static-function-decl -fno-gnu-block-scope-static-function-decl -c %s 2>&1 | FileCheck %s --check-prefix=DISABLE
// RUN: %clang -std=gnu89 -fgnu-block-scope-static-function-decl -fsyntax-only %s
// RUN: not %clang -x c++ -std=c++98 -fgnu-block-scope-static-function-decl -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CXX

static void driver_target(void);
void driver_function(void) {
  static void driver_target(void);
  driver_target();
}

// ENABLE: "-fgnu-block-scope-static-function-decl"
// DISABLE-NOT: "-fgnu-block-scope-static-function-decl"
// CXX: error: invalid argument '-fgnu-block-scope-static-function-decl' only allowed with 'C or Objective-C'
