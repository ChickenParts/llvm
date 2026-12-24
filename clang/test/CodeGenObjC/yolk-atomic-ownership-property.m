// RUN: not %clang_cc1 -triple x86_64-unknown-none -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s 2>&1 | FileCheck %s --check-prefix=ERR --implicit-check-not='Assertion' --implicit-check-not='UNREACHABLE' --implicit-check-not='Stack dump'

typedef struct YolkClass *Class;

__attribute__((objc_root_class))
@interface YolkAtomicOwnership {
  Class isa;
  id retainedObject;
  id copiedObject;
}
@property(atomic, retain) id retainedObject;
@property(atomic, copy) id copiedObject;
@end

@implementation YolkAtomicOwnership
@synthesize retainedObject;
@synthesize copiedObject;
@end

// ERR-COUNT-2: error: Yolk Objective-C ABI v1: atomic retained/copied properties are unsupported
