// UNSUPPORTED: system-windows
// RUN: mkdir -p %t/linux/usr/lib/gcc/x86_64-linux-gnu/99
// RUN: touch %t/linux/usr/lib/gcc/x86_64-linux-gnu/99/crtbegin.o
// RUN: %clang --target=x86_64-unknown-chickenos-gnu --sysroot=%t/linux --gcc-toolchain=%t/linux/usr -v -E -x c %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=NO-LINUX
// NO-LINUX-NOT: Selected GCC installation:
// NO-LINUX: End of search list.

// RUN: mkdir -p %t/usr/lib/gcc/x86_64-unknown-chickenos-gnu/10 %t/usr/lib/gcc/x86_64-linux-gnu/99
// RUN: touch %t/usr/lib/gcc/x86_64-unknown-chickenos-gnu/10/crtbegin.o %t/usr/lib/gcc/x86_64-linux-gnu/99/crtbegin.o
// RUN: %clang --target=x86_64-unknown-chickenos-gnu --sysroot=%t --gcc-toolchain=%t/usr -v -E -x c %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=CHICKEN
// CHICKEN: Selected GCC installation: {{.*}}/x86_64-unknown-chickenos-gnu/10
// RUN: %clang --target=x86_64-unknown-linux-gnu --sysroot=%t --gcc-toolchain=%t/usr -v -E -x c %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=LINUX
// RUN: %clang --target=x86_64-unknown-chickenos-gnu --sysroot=%t --gcc-toolchain=%t/usr --gcc-triple=x86_64-linux-gnu -v -E -x c %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=LINUX
// RUN: %clang --target=x86_64-unknown-chickenos-gnu --gcc-install-dir=%t/usr/lib/gcc/x86_64-linux-gnu/99 -v -E -x c %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=LINUX
// LINUX: Selected GCC installation: {{.*}}/x86_64-linux-gnu/99
