// RUN: %clang_cc1 -fnext-legacy-objc -fsyntax-only -verify=legacy %s
// RUN: %clang_cc1 -fsyntax-only -verify=strict %s

@class Other;

__attribute__((objc_root_class))
@interface Root { int x; }
+ (Root *)make;
@end
@implementation Root
+ (Root *)make {
  self = (Root *)0; // strict-error {{incompatible pointer types assigning to 'Class' from 'Root *'}}
  x = 42; // strict-error {{instance variable 'x' accessed in class method}}
  Other *other = (Other *)0;
  self = other; // legacy-error {{incompatible pointer types assigning to 'Root *' from 'Other *'}} strict-error {{incompatible pointer types assigning to 'Class' from 'Other *'}}
  return self; // strict-error {{incompatible pointer types returning 'Class' from a function with result type 'Root *'}}
}
@end
