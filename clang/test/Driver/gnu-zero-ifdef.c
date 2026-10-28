// RUN: %clang -### -std=gnu89 -fgnu-zero-ifdef -c %s 2>&1 | FileCheck %s --check-prefix=ON
// RUN: %clang -### -std=gnu89 -fgnu-zero-ifdef -fno-gnu-zero-ifdef -c %s 2>&1 | FileCheck %s --check-prefix=OFF
// RUN: %clang -### -std=gnu89 -fno-gnu-zero-ifdef -fgnu-zero-ifdef -c %s 2>&1 | FileCheck %s --check-prefix=ON
// ON: "-fgnu-zero-ifdef"
// OFF-NOT: "-fgnu-zero-ifdef"
// RUN: not %clang -std=gnu89 -fgnu-zero-ifdef -D0=1 -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=BADMACRO
// BADMACRO: error: macro name must be an identifier
