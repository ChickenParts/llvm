// RUN: %clang -### -c -fsso-struct=big-endian %s 2>&1 | FileCheck %s --check-prefix=BIG
// RUN: %clang -### -c -fsso-struct=little-endian %s 2>&1 | FileCheck %s --check-prefix=LITTLE
// RUN: %clang -### -c -fsso-struct=native %s 2>&1 | FileCheck %s --check-prefix=NATIVE
// RUN: not %clang -fsyntax-only -fsso-struct=sideways %s 2>&1 | FileCheck %s --check-prefix=INVALID

// BIG: "-cc1"
// BIG-SAME: "-fsso-struct=big-endian"
// LITTLE: "-cc1"
// LITTLE-SAME: "-fsso-struct=little-endian"
// NATIVE: "-cc1"
// NATIVE-SAME: "-fsso-struct=native"
// INVALID: error: invalid value 'sideways' in '-fsso-struct=sideways'

int value;
