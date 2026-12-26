// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple aarch64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-cpu generic-rv64 -target-feature +m -target-feature +a -target-feature +f -target-feature +d -target-feature +c -target-abi lp64d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-abi lp64 -target-cpu generic-rv64 -target-feature -f -target-feature -d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: not %clang_cc1 -triple i386-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s 2>&1 | FileCheck %s --check-prefix=TARGETERR
// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-obj -o %t.o %s
// RUN: llvm-readobj --sections --relocations --symbols %t.o | FileCheck %s --check-prefix=ELF --implicit-check-not=objc_msg_lookup --implicit-check-not=objc_msgSend --implicit-check-not=__objc_exec_class --implicit-check-not=__gnu_objc

// Protocols and categories use only native Yolk descriptors. In particular,
// a protocol expression resolves through the canonical runtime hook and a
// category's super send starts at the target class's superclass.
// CHECK-DAG: section ".yolk.objc.protocol"
// CHECK-DAG: section ".yolk.objc.protocol.methods"
// CHECK-DAG: section ".yolk.objc.protocol.refs"
// CHECK-DAG: section ".yolk.objc.conformance"
// CHECK-DAG: section ".yolk.objc.conformance.protocols"
// CHECK-DAG: section ".yolk.objc.category"
// CHECK-DAG: section ".yolk.objc.category.methods"
// CHECK-DAG: c"YolkProtocolBase\00"
// CHECK-DAG: c"YolkProtocolChild\00"
// CHECK-DAG: c"YolkExtensionOnly\00"
// CHECK-DAG: c"Extras\00"
// CHECK-DAG: i32 3, i32 0
// CHECK-DAG: i32 48, i32 17, i64
// CHECK-DAG: call ptr @yolk_objc_get_protocol_v1
// CHECK-DAG: call ptr @yolk_objc_resolve_super_v1
// CHECK-NOT: objc_msg_lookup
// CHECK-NOT: objc_msgSend
// CHECK-NOT: __objc_exec_class
// TARGETERR: Yolk Objective-C ABI v1: unsupported targets other than x86-64, AArch64, and RISC-V ELF LP64 little-endian (RISC-V lp64/lp64d)

// ELF-DAG: Name: .yolk.objc.protocol
// ELF-DAG: Name: .yolk.objc.protocol.methods
// ELF-DAG: Name: .yolk.objc.protocol.refs
// ELF-DAG: Name: .rela.yolk.objc.protocol
// ELF-DAG: Name: .yolk.objc.conformance
// ELF-DAG: Name: .yolk.objc.category
// ELF-DAG: Name: .yolk.objc.category.methods
// ELF-DAG: R_X86_64_64 .yolk.objc.protocol.methods
// ELF-DAG: R_X86_64_PLT32 yolk_objc_get_protocol_v1
// ELF-DAG: R_X86_64_PLT32 yolk_objc_resolve_super_v1
// ELF-DAG: Name: yolk_objc_get_protocol_v1
// ELF-DAG: Name: yolk_objc_resolve_super_v1

@protocol YolkForward;

@protocol YolkProtocolBase
- (int)baseValue:(int)value;
@optional
+ (int)optionalFactory;
@end

@protocol YolkProtocolChild <YolkProtocolBase, YolkForward>
@required
- (int)requiredValue;
@end

@protocol YolkForward
@end

@protocol YolkExtensionOnly
@end

__attribute__((objc_root_class))
@interface YolkRoot
- (int)rootValue;
@end

@implementation YolkRoot
- (int)rootValue { return 17; }
@end

@interface YolkWidget : YolkRoot <YolkProtocolChild>
@end

// Class-extension adoption must be folded into the class conformance set.
@interface YolkWidget () <YolkExtensionOnly>
@end

@implementation YolkWidget
- (int)baseValue:(int)value { return value; }
- (int)requiredValue { return 1; }
@end

@protocol YolkCategoryProtocol
- (int)extraValue;
@end

@interface YolkWidget (Extras) <YolkCategoryProtocol>
- (int)extraValue;
@end

@implementation YolkWidget (Extras)
- (int)extraValue { return [super rootValue]; }
+ (int)optionalFactory { return 2; }
@end

id yolk_protocol_literal(void) {
  return @protocol(YolkProtocolChild);
}
