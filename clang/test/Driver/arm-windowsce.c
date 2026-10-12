// RUN: %clang -### --target=armv4-unknown-windowsce -mcpu=strongarm1100 -marm -c %s 2>&1 | FileCheck %s --check-prefix=CE
// RUN: %clang -### --target=armv7-unknown-windows-msvc -c %s 2>&1 | FileCheck %s --check-prefix=DESKTOP

// CE: "-cc1" "-triple" "armv4-unknown-windowsce"
// CE: "-target-cpu" "strongarm1100"
// CE-NOT: "-target-feature" "+thumb-mode"
// CE-NOT: "-target-feature" "+noarm"

// DESKTOP: "-cc1" "-triple" "thumbv7-unknown-windows-msvc19.33.0"

int ce_add(int lhs, int rhs) { return lhs + rhs; }
