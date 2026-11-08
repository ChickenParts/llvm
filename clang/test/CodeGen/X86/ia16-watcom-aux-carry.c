// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -fwatcom-compat -emit-llvm -o - %s | FileCheck %s
#pragma aux status parm [ax] value [cf]
_Bool status(unsigned);
#pragma aux result parm [ax] value [ax cf]
unsigned long result(unsigned);
_Bool call_status(unsigned x) { return status(x); }
// CHECK: call x86_watcallcc{{.*}} i1 @status_{{.*}} #[[BOOL:[0-9]+]]
unsigned long call_result(unsigned x) { return result(x); }
// CHECK: call x86_watcallcc{{.*}} i32 @result_{{.*}} #[[PACKED:[0-9]+]]
// CHECK-DAG: attributes #[[BOOL]] = {{.*}}"watcom_value_cf"="bool"
// CHECK-DAG: attributes #[[PACKED]] = {{.*}}"watcom_value_cf"="axcf"
