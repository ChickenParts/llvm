// RUN: %clang_cc1 -triple m68k-next-nextstep -fnext-legacy-objc -emit-llvm -o - %s | FileCheck %s

__attribute__((objc_root_class))
@interface Root { int first; int second; }
+ (Root *)make: (Root *)object;
@end
@implementation Root
+ (Root *)make: (Root *)object {
  self = object;
  second = 42;
  return self;
}
@end
// CHECK-LABEL: define internal ptr @"\01+[Root make:]"
// CHECK: store ptr {{.*}}, ptr [[SELF:%.*]]
// CHECK: store ptr {{.*}}, ptr [[SELF]]
// CHECK: [[OBJ:%.*]] = load ptr, ptr [[SELF]]
// CHECK: getelementptr inbounds i8, ptr [[OBJ]], i32 4
// CHECK: store i32 42
// CHECK: load ptr, ptr [[SELF]]
