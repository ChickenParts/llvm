// RUN: %clang_cc1 -triple x86_64-unknown-none -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR --implicit-check-not=__objc_exec_class
// RUN: %clang_cc1 -triple aarch64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-cpu generic-rv64 -target-feature +m -target-feature +a -target-feature +f -target-feature +d -target-feature +c -target-abi lp64d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-abi lp64 -target-cpu generic-rv64 -target-feature -f -target-feature -d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple x86_64-unknown-none -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-obj -o %t.o %s
// RUN: llvm-readobj --sections %t.o | FileCheck %s --check-prefix=ELF

void yolk_pool_only(void) {
  @autoreleasepool {
  }
}

// The hooks alone keep an empty v1 module so the loader can admit/reject the
// pool feature before any class publication.
// IR-DAG: i32 1263292249, i16 1, i16 0, i32 48, i32 64, i64 0, ptr null, i64 0, ptr null
// IR-DAG: call ptr @yolk_objc_pool_push_v1()
// IR-DAG: call void @yolk_objc_pool_pop_v1(ptr {{.*}})
// IR-DAG: section ".yolk.objc.module"
// IR-NOT: section ".yolk.objc.class"

// ELF-DAG: Name: .yolk.objc.module
// ELF-NOT: Name: .yolk.objc.class
