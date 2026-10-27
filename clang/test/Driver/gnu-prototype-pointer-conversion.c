// RUN: %clang -### -std=gnu89 -fgnu-prototype-pointer-conversion -c %s 2>&1 | FileCheck %s --check-prefix=ON
// RUN: %clang -### -std=gnu89 -fgnu-prototype-pointer-conversion -fno-gnu-prototype-pointer-conversion -c %s 2>&1 | FileCheck %s --check-prefix=OFF
// RUN: %clang -### -std=gnu89 -fno-gnu-prototype-pointer-conversion -fgnu-prototype-pointer-conversion -c %s 2>&1 | FileCheck %s --check-prefix=ON
// ON: "-fgnu-prototype-pointer-conversion"
// OFF-NOT: "-fgnu-prototype-pointer-conversion"
