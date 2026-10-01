// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Objective-C smoke using only the original NeXTSTEP SDK runtime.
// Exercises a real Object subclass: an initialized int ivar, an override
// calling super, a category method, and class/instance message sends.
#include <stdio.h>
#include <objc/Object.h>

@interface ObjCCheck : Object {
  int value;
}
- (id)init;
- (int)value;
- (int)advance;
@end

@implementation ObjCCheck
- (id)init {
  // Override of Object's own -init; the super call runs original setup.
  self = [super init];
  if (self)
    value = 41;
  return self;
}
- (int)value {
  return value;
}
- (int)advance {
  value += 1;
  return value;
}
@end

@interface ObjCCheck (Doubled)
- (int)doubled;
@end

@implementation ObjCCheck (Doubled)
- (int)doubled {
  return [self value] * 2;
}
@end

int main(int argc, char **argv) {
  ObjCCheck *check;
  int seeded, advanced, doubled;
  if (argc < 1 || !argv || !argv[0])
    return 1;
  // Class message send (alloc) plus instance message send (init override).
  check = [[ObjCCheck alloc] init];
  if (check == nil)
    return 2;
  // Initialized int ivar, set by the override that called super.
  seeded = [check value];
  if (seeded != 41) {
    [check free];
    return 3;
  }
  advanced = [check advance];
  if (advanced != 42) {
    [check free];
    return 4;
  }
  // Category method, which itself sends an instance message.
  doubled = [check doubled];
  if (doubled != 84) {
    [check free];
    return 5;
  }
  // The original NeXT printf returns zero on success, negative (EOF) on error.
  if (printf("LLVM-NEXTSTEP-OBJC-PASS argc=%d\n", argc) < 0) {
    [check free];
    return 6;
  }
  // Original Object cleanup; return 0 only after every check passed.
  [check free];
  return 0;
}
