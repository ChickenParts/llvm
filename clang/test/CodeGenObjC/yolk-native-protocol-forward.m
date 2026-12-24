// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s | FileCheck %s

// A protocol can be forward-declared and referenced before its definition.
// The translation unit emits one descriptor for the completed definition;
// each protocol literal still asks the runtime for the canonical handle.
// CHECK-COUNT-1: section ".yolk.objc.protocol"
// CHECK-COUNT-2: call ptr @yolk_objc_get_protocol_v1
// CHECK-NOT: __objc_exec_class
// CHECK-NOT: objc_getProtocol

@protocol YolkLate;
@protocol YolkLate;

@protocol YolkLate
- (int)value;
@end

id yolk_first_protocol_ref(void) { return @protocol(YolkLate); }
id yolk_second_protocol_ref(void) { return @protocol(YolkLate); }
