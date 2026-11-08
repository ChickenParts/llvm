// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -fwatcom-compat -emit-llvm -o - %s | FileCheck %s
#pragma aux exact parm [bx] value [ax] modify exact [ax]
unsigned exact(unsigned);
unsigned use_exact(unsigned x) { return exact(x); }
// CHECK: call x86_watcallcc{{.*}} @exact_{{.*}} #[[CALL:[0-9]+]]
// CHECK: attributes #[[CALL]] = {{.*}}"watcom_modify_exact"="ax"
