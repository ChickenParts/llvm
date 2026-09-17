// REQUIRES: x86-registered-target
// Driver: -fwatcom-compat is accepted for IA-16 and rejected elsewhere.
// RUN: %clang --target=ia16-pc-msdos -fwatcom-compat -S -emit-llvm -o - %s | FileCheck %s
// RUN: not %clang --target=x86_64-linux-gnu -fwatcom-compat -S -emit-llvm -o - %s 2>&1 | FileCheck --check-prefix=CHECK-REJECT %s

int plain(unsigned short a) { return a; }
// CHECK: define{{.*}} @plain(
// CHECK-REJECT: error: unsupported option '-fwatcom-compat' for target
