// RUN: %clang_cc1 -x objective-c-header -fnext-legacy-objc -emit-pch -o %t.legacy.pch %S/Inputs/next-legacy-objc.h
// RUN: %clang_cc1 -x objective-c -fnext-legacy-objc -include-pch %t.legacy.pch -fsyntax-only %s
// RUN: not %clang_cc1 -x objective-c -include-pch %t.legacy.pch -fsyntax-only %s 2>&1 | FileCheck %s
// RUN: %clang_cc1 -x objective-c-header -emit-pch -o %t.strict.pch %S/Inputs/next-legacy-objc.h
// RUN: not %clang_cc1 -x objective-c -fnext-legacy-objc -include-pch %t.strict.pch -fsyntax-only %s 2>&1 | FileCheck %s
// CHECK: error: {{.*}}NeXT legacy Objective-C{{.*}}

@implementation LegacyRoot
+ (LegacyRoot *)make:(LegacyRoot *)object {
  self = object;
  value = 42;
  return self;
}
@end
