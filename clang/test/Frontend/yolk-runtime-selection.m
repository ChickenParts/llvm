// RUN: %clang_cc1 -x objective-c -fobjc-runtime=yolk -fsyntax-only %s
// RUN: %clang_cc1 -x objective-c -fobjc-runtime=yolk-1.0 -fsyntax-only %s
// RUN: not %clang_cc1 -x objective-c -fobjc-runtime=yolk-2.0 -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=BAD-VERSION
// RUN: not %clang_cc1 -x objective-c -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s 2>&1 | FileCheck %s --check-prefix=NO-IR
// RUN: not %clang_cc1 -x objective-c -fobjc-runtime=yolk-1.0 -emit-obj -o /dev/null %s 2>&1 | FileCheck %s --check-prefix=NO-IR
//
// Native Yolk mode is a *different* compiler ABI, not a spelling for GCC,
// GNUstep, ObjFW, NeXT or Apple. While the independent emitter is under
// construction, semantic analysis must work but emitting any ObjC module
// must diagnose the missing backend instead of producing foreign metadata.
//
// BAD-VERSION: error: unknown or ill-formed Objective-C runtime
// NO-IR: error: native Yolk Objective-C ABI v1 code generation is not implemented
// NO-IR-SAME: refusing to emit GNU or Apple runtime metadata as a fallback
// NO-IR-NOT: __objc_exec_class
// NO-IR-NOT: objc_msg_lookup
// NO-IR-NOT: objc_msgSend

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
