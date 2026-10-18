// RUN: %clang -### -fgnu-conditional-lvalues -fnext-argument-evaluation-order -c %s 2>&1 | FileCheck %s --check-prefix=ON
// RUN: %clang -### -fgnu-conditional-lvalues -fno-gnu-conditional-lvalues -fnext-argument-evaluation-order -fno-next-argument-evaluation-order -c %s 2>&1 | FileCheck %s --check-prefix=OFF
// RUN: %clang -### -fno-gnu-conditional-lvalues -fgnu-conditional-lvalues -fno-next-argument-evaluation-order -fnext-argument-evaluation-order -c %s 2>&1 | FileCheck %s --check-prefix=ON
// RUN: %clang -x c -fgnu-conditional-lvalues -fnext-argument-evaluation-order -fsyntax-only %s
// RUN: %clang -x objective-c -fgnu-conditional-lvalues -fnext-argument-evaluation-order -fsyntax-only %s
// RUN: %clang -x c++ -fgnu-conditional-lvalues -fsyntax-only %s
// RUN: %clang -x objective-c++ -fgnu-conditional-lvalues -fsyntax-only %s
// RUN: not %clang -x c++ -fnext-argument-evaluation-order -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CXX
// RUN: not %clang -x objective-c++ -fnext-argument-evaluation-order -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CXX
// RUN: %clang -x c++ -fnext-argument-evaluation-order -fno-next-argument-evaluation-order -fsyntax-only %s
int driver_test(void) { return 0; }
// ON: "-fgnu-conditional-lvalues"
// ON-SAME: "-fnext-argument-evaluation-order"
// OFF-NOT: "-fgnu-conditional-lvalues"
// OFF-NOT: "-fnext-argument-evaluation-order"
// CXX: error: invalid argument '-fnext-argument-evaluation-order' only allowed with 'C or Objective-C'
