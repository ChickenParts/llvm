// RUN: %clang_cc1 -fnext-legacy-objc -fsyntax-only -verify %s
@class Other;

__attribute__((objc_root_class))
@interface Root { int value; }
+ (int)shared;
- (id)shared;
+ (id)probe;
@end
@implementation Root
+ (int)shared { return 1; }
- (id)shared { return self; }
+ (id)probe {
  self = (Other *)0;
  id before = [self shared];
  value = 42;
  self = (Other *)0; // expected-error {{incompatible pointer types assigning to 'Root *' from 'Other *'}}
  id after = [self shared];
  return before ? before : after;
}
@end
