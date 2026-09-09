// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu \
// RUN:   -fobjc-runtime=teratoma-1.0 -emit-llvm -o - %s | FileCheck %s
//
// Teratoma's bootstrap ABI intentionally reuses Clang's fragile GNU metadata
// emitter, but the spelling is project-owned and does not select GCC itself.

__attribute__((objc_root_class))
@interface TomaRoot
+ (id)alloc;
- (int)value;
@end

@implementation TomaRoot
+ (id)alloc { return (id)0; }
- (int)value { return 23; }
@end

int probe(TomaRoot *object) {
  return [object value];
}

// CHECK: define{{.*}} i32 @probe
// CHECK: call{{.*}} @objc_msg_lookup
// CHECK: define internal void @.objc_load_function
// CHECK: call void (ptr, ...) @__objc_exec_class
