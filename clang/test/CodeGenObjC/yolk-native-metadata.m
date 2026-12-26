// RUN: %clang_cc1 -triple x86_64-unknown-none -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s | FileCheck %s --check-prefix=YOLK
// RUN: %clang_cc1 -triple aarch64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: %clang -target aarch64-unknown-none-elf -mgeneral-regs-only -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -c -o /dev/null %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-cpu generic-rv64 -target-feature +m -target-feature +a -target-feature +f -target-feature +d -target-feature +c -target-abi lp64d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-abi lp64 -target-cpu generic-rv64 -target-feature -f -target-feature -d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
//
// A real Clang IRGen test, not a metadata struct fixture or a GNU adapter.
// It emits a compiler-defined Objective-C class, two method bodies, an ivar
// descriptor and a versioned module. No runtime library is linked here.
//
// YOLK-DAG: section ".yolk.objc.methods"
// YOLK-DAG: section ".yolk.objc.ivars"
// YOLK-DAG: section ".yolk.objc.class"
// YOLK-DAG: section ".yolk.objc.classrefs"
// YOLK-DAG: section ".yolk.objc.selref"
// YOLK-DAG: section ".yolk.objc.selectorrefs"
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

/* The module contains both a root and a subclass, with real class methods.
 * Inheritance metadata references the lexical superclass name without
 * embedding foreign Objective-C metaclass structures. */
@interface YolkNativeDerived : YolkNativeRoot
+ (unsigned long)identifier;
@end

@implementation YolkNativeDerived
+ (unsigned long)identifier { return 0x594f4c4bUL; }
@end

/* Compiler-generated @selector references are writable native cells in
 * .yolk.objc.selref and linked through the module's pointer table. */
typedef struct YolkNativeSelector *SEL;

SEL yolk_native_selector_reference(void) {
  return @selector(setSeed:);
}
