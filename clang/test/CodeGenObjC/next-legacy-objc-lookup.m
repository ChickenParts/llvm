// RUN: %clang_cc1 -triple m68k-next-nextstep -fnext-legacy-objc -fno-builtin -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple m68k-next-nextstep -fnext-legacy-objc -emit-llvm -o - %s | FileCheck %s

id lookup(float f, char c) { return objc_getClass("Root", f, c); }
// CHECK-LABEL: define{{.*}} ptr @lookup(
// CHECK: fpext float {{.*}} to double
// CHECK: sext i8 {{.*}} to i32
// CHECK: call ptr @objc_getClass(ptr {{.*}}, double {{.*}}, i32 {{.*}})
// CHECK: declare ptr @objc_getClass(...)
id meta(void) { return objc_getMetaClass("Root"); }
// CHECK-LABEL: define{{.*}} ptr @meta(
// CHECK: call ptr @objc_getMetaClass(ptr {{.*}})
// CHECK: declare ptr @objc_getMetaClass(...)
