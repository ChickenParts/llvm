// RUN: %clang -### -std=gnu89 -fgnu-object-redecl-qualifiers -c %s 2>&1 | FileCheck %s --check-prefix=ENABLE
// RUN: %clang -### -std=gnu89 -fgnu-object-redecl-qualifiers -fno-gnu-object-redecl-qualifiers -c %s 2>&1 | FileCheck %s --check-prefix=DISABLE
// RUN: %clang -std=gnu89 -fgnu-object-redecl-qualifiers -fsyntax-only %s
// RUN: not %clang -x c++ -std=c++98 -fgnu-object-redecl-qualifiers -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CXX

extern int driver_object;
const int driver_object = 1;

// ENABLE: "-fgnu-object-redecl-qualifiers"
// DISABLE-NOT: "-fgnu-object-redecl-qualifiers"
// CXX: error: invalid argument '-fgnu-object-redecl-qualifiers' only allowed with 'C or Objective-C'
