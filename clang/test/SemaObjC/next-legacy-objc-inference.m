// RUN: %clang_cc1 -fnext-legacy-objc -fsyntax-only -verify=inferred %s
// RUN: %clang_cc1 -fnext-legacy-objc -fno-objc-infer-related-result-type -fsyntax-only -verify=disabled %s
// disabled-no-diagnostics

@interface Root
+ (id)alloc; // inferred-note {{class method 'alloc' is assumed to return an instance of its receiver type}}
@end
@interface Other
@end
Other *f(void) { return [Root alloc]; } // inferred-error {{incompatible pointer types returning 'Root *' from a function with result type 'Other *'}}
