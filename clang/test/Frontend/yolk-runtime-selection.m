// RUN: %clang_cc1 -x objective-c -std=c23 -fobjc-runtime=yolk -fsyntax-only %s
// RUN: %clang_cc1 -x objective-c -std=c23 -fobjc-runtime=yolk-1.0 -fsyntax-only %s
// RUN: not %clang_cc1 -x objective-c -std=c23 -fobjc-runtime=yolk-2.0 -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=BAD-VERSION
//
// Native Yolk mode is an independent Objective-C compiler ABI.
// C23 is the underlying C-language mode. This test only validates parsing
// and semantic analysis; native IR/ELF emission is tested separately.
// BAD-VERSION: error: unknown or ill-formed Objective-C runtime

__attribute__((objc_root_class))
@interface YolkRoot {
  unsigned long value;
}
- (void)setValue:(unsigned long)v;
- (unsigned long)getValue;
@end

@interface YolkDerived : YolkRoot
- (unsigned long)getValue;
@end

@implementation YolkRoot
- (void)setValue:(unsigned long)v { value = v; }
- (unsigned long)getValue { return value; }
@end

@implementation YolkDerived
- (unsigned long)getValue { return [super getValue] + 1UL; }
@end
