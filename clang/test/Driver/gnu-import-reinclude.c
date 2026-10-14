// RUN: %clang -### -fgnu-import-reinclude -c %s 2>&1 | FileCheck %s --check-prefix=ON
// RUN: %clang -### -fgnu-import-reinclude -fno-gnu-import-reinclude -c %s 2>&1 | FileCheck %s --check-prefix=OFF
// RUN: %clang -fgnu-import-reinclude -fno-gnu-import-reinclude -fsyntax-only -x c++ %s
// RUN: not %clang -fgnu-import-reinclude -fsyntax-only -x c++ %s 2>&1 | FileCheck %s --check-prefix=CXX
// RUN: not %clang -fgnu-import-reinclude -fsyntax-only -x objective-c++ %s 2>&1 | FileCheck %s --check-prefix=OBJCXX
// RUN: not %clang -fgnu-import-reinclude -fmodules -fsyntax-only -x c %s 2>&1 | FileCheck %s --check-prefix=MODULES

// ON: "-fgnu-import-reinclude"
// OFF-NOT: "-fgnu-import-reinclude"
// CXX: argument '-fgnu-import-reinclude' not allowed with 'C++'
// OBJCXX: argument '-fgnu-import-reinclude' not allowed with 'Objective-C++'
// MODULES: argument '-fgnu-import-reinclude' not allowed with '-fmodules'

int import_reinclude_driver_test;
