// RUN: %clang -### -c %s 2>&1 | FileCheck %s --check-prefix=OFF
// RUN: %clang -### -fgnu-implicit-function-redeclarations -c %s 2>&1 | FileCheck %s --check-prefix=ON
// RUN: %clang -### -fgnu-implicit-function-redeclarations -fno-gnu-implicit-function-redeclarations -c %s 2>&1 | FileCheck %s --check-prefix=OFF
// RUN: %clang -### -fno-gnu-implicit-function-redeclarations -fgnu-implicit-function-redeclarations -c %s 2>&1 | FileCheck %s --check-prefix=ON
// RUN: %clang -x c -fgnu-implicit-function-redeclarations -fsyntax-only %s
// RUN: %clang -x objective-c -fgnu-implicit-function-redeclarations -fsyntax-only %s
// RUN: not %clang -x c++ -fgnu-implicit-function-redeclarations -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CXX
// RUN: not %clang -x objective-c++ -fgnu-implicit-function-redeclarations -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CXX
// RUN: %clang -x c++ -fgnu-implicit-function-redeclarations -fno-gnu-implicit-function-redeclarations -fsyntax-only %s
int driver_test(void) { return 0; }
// ON: "-fgnu-implicit-function-redeclarations"
// OFF-NOT: "-fgnu-implicit-function-redeclarations"
// CXX: error: invalid argument '-fgnu-implicit-function-redeclarations' only allowed with 'C or Objective-C'
