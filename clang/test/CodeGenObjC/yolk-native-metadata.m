// RUN: %clang_cc1 -triple x86_64-unknown-none -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s | FileCheck %s --check-prefix=YOLK
//
// A real Clang IRGen test, not a metadata struct fixture or a GNU adapter.
// It emits a compiler-defined Objective-C class, two method bodies, an ivar
// descriptor and a versioned module. No runtime library is linked here.
//
// YOLK-DAG: section ".yolk.objc.methods"
// YOLK-DAG: section ".yolk.objc.ivars"
// YOLK-DAG: section ".yolk.objc.class"
// YOLK-DAG: section ".yolk.objc.classrefs"
// YOLK: i32 1263292249
// YOLK-SAME: section ".yolk.objc.module"
// YOLK-NOT: __objc_exec_class
// YOLK-NOT: objc_msg_lookup
// YOLK-NOT: objc_msgSend

typedef struct YolkClass *Class;

__attribute__((objc_root_class))
@interface YolkNativeRoot {
  Class isa;
  unsigned long seed;
}
- (void)setSeed:(unsigned long)value;
- (unsigned long)seed;
@end

@implementation YolkNativeRoot
- (void)setSeed:(unsigned long)value { seed = value; }
- (unsigned long)seed { return seed; }
@end
