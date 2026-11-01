// RUN: %clang_cc1 -fnext-legacy-objc -fsyntax-only -verify %s
// expected-no-diagnostics

@class Other;

__attribute__((objc_root_class))
@interface Root { int value; }
+ (int)classValue;
- (int)instanceValue;
+ (int)probe;
@end
@implementation Root
+ (int)classValue { return 1; }
- (int)instanceValue { return 2; }
+ (int)probe {
  int before = [self classValue];
  Other *other = (Other *)0;
  self = other;
  self = (id)0;
  value = 42;
  return before + [self instanceValue];
}
@end
