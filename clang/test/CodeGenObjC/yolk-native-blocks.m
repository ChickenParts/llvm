// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fblocks -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR --implicit-check-not=_Block_object_assign --implicit-check-not=_Block_object_dispose --implicit-check-not=_NSConcreteGlobalBlock --implicit-check-not=_NSConcreteStackBlock
// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fblocks -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s | FileCheck %s --check-prefix=META
// RUN: %clang_cc1 -triple aarch64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fblocks -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-cpu generic-rv64 -target-feature +m -target-feature +a -target-feature +f -target-feature +d -target-feature +c -target-abi lp64d -x objective-c -std=c23 -ffreestanding -fblocks -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-abi lp64 -target-cpu generic-rv64 -target-feature -f -target-feature -d -x objective-c -std=c23 -ffreestanding -fblocks -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fblocks -fobjc-runtime=yolk-1.0 -emit-obj -o %t.o %s
// RUN: llvm-readobj --sections --relocations --symbols %t.o | FileCheck %s --check-prefix=ELF --implicit-check-not=_Block_object_assign --implicit-check-not=_Block_object_dispose --implicit-check-not=_NSConcreteGlobalBlock --implicit-check-not=_NSConcreteStackBlock
// RUN: not %clang_cc1 -triple x86_64-pc-windows-msvc -x objective-c -std=c23 -ffreestanding -fblocks -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s 2>&1 | FileCheck %s --check-prefix=TARGETERR

// Yolk uses Clang's ordinary block literal, descriptor, capture and byref
// lowering. Its runtime hooks and class objects are private to the Yolk ABI.
// Ownership is carried by generated copy/dispose helpers, so the optional
// legacy extended-layout bitmap is absent.

typedef void (^YolkBlock)(void);

void yolk_consume_block(YolkBlock block);

YolkBlock yolk_make_nested_block(id object) {
  __block id shared = object;
  int captured_value = 7;
  YolkBlock inner = ^{
    shared = object;
    (void)captured_value;
  };
  YolkBlock outer = ^{
    inner();
    shared = object;
  };
  yolk_consume_block(outer);
  return outer;
}

void yolk_invoke_block(YolkBlock block) { block(); }

YolkBlock yolk_global_block(void) { return ^{}; }

// IR-DAG: @yolk_objc_global_block_class_v1 = external global i8
// IR-DAG: @yolk_objc_stack_block_class_v1 = external global i8
// IR-DAG: declare void @yolk_objc_block_object_assign_v1(
// IR-DAG: declare void @yolk_objc_block_object_dispose_v1(
// IR-DAG: %struct.__block_byref_shared = type { ptr, ptr, i32, i32, ptr, ptr, ptr }
// IR-DAG: store i32 1107296256,
// IR-DAG: @__block_literal_global = internal constant {{.*}}i32 1342177280,
// IR-DAG: store i32 1375731712,
// IR-DAG: call void @yolk_objc_block_object_assign_v1(ptr {{.*}}, ptr {{.*}}, i32 3)
// IR-DAG: call void @yolk_objc_block_object_assign_v1(ptr {{.*}}, ptr {{.*}}, i32 7)
// IR-DAG: call void @yolk_objc_block_object_assign_v1(ptr {{.*}}, ptr {{.*}}, i32 8)
// IR-LABEL: define{{.*}} @yolk_invoke_block(
// IR: load ptr,
// IR: call void %
// IR-LABEL: define{{.*}} @yolk_global_block(
// IR: ret ptr @__block_literal_global

// META: i32 1263292249, i16 1, i16 0, i32 48, i32 8,
// META-SAME: section ".yolk.objc.module"
// ELF-DAG: Name: .yolk.objc.module
// ELF-DAG: Name: yolk_objc_global_block_class_v1
// ELF-DAG: Name: yolk_objc_stack_block_class_v1
// ELF-DAG: Name: yolk_objc_block_object_assign_v1
// ELF-DAG: Name: yolk_objc_block_object_dispose_v1
// TARGETERR: Yolk Objective-C ABI v1: unsupported targets other than x86-64, AArch64, and RISC-V ELF LP64 little-endian (RISC-V lp64/lp64d)
