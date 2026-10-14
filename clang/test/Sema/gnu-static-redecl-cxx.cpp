// RUN: not %clang_cc1 -x c++ -std=c++98 -fgnu-static-redecl -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CXX
// RUN: not %clang_cc1 -x objective-c++ -std=c++98 -fgnu-static-redecl -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=OBJCXX

extern int function(void);
static int function(void) { return 1; }

// CXX: error: invalid argument '-fgnu-static-redecl' only allowed with 'C or Objective-C'
// OBJCXX: error: invalid argument '-fgnu-static-redecl' only allowed with 'C or Objective-C'
