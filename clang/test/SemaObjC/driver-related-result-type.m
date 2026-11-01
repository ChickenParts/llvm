// RUN: %clang -target x86_64-unknown-linux-gnu -fsyntax-only -Werror=incompatible-pointer-types -fno-objc-infer-related-result-type %s
// RUN: not %clang -target x86_64-unknown-linux-gnu -fsyntax-only -Werror=incompatible-pointer-types -fno-objc-infer-related-result-type -fobjc-infer-related-result-type %s 2>&1 | FileCheck %s
// CHECK: error: incompatible pointer types returning 'Root *' from a function with result type 'Other *'

@interface Root
+ (id)alloc;
@end
@interface Other
@end
Other *f(void) { return [Root alloc]; }
