// RUN: %clang_cc1 -x objective-c -fobjc-runtime=macosx -O1 -fkeep-static-functions -emit-llvm %s -o - -triple x86_64-apple-darwin | FileCheck %s

static int unused_c_function(void) { return 17; }

// CHECK: @llvm{{(\.compiler)?}}.used = appending global [1 x ptr] [ptr @unused_c_function]
// CHECK: define internal {{.*}}@unused_c_function(
