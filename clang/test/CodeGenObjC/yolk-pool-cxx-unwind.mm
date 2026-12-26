// RUN: %clang_cc1 -triple x86_64-unknown-none -x objective-c++ -std=c++23 -ffreestanding -fobjc-runtime=yolk-1.0 -fexceptions -fcxx-exceptions -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple aarch64-unknown-none-elf -x objective-c++ -std=c++23 -ffreestanding -fobjc-runtime=yolk-1.0 -fexceptions -fcxx-exceptions -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-cpu generic-rv64 -target-feature +m -target-feature +a -target-feature +f -target-feature +d -target-feature +c -target-abi lp64d -x objective-c++ -std=c++23 -ffreestanding -fobjc-runtime=yolk-1.0 -fexceptions -fcxx-exceptions -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-abi lp64 -target-cpu generic-rv64 -target-feature -f -target-feature -d -x objective-c++ -std=c++23 -ffreestanding -fobjc-runtime=yolk-1.0 -fexceptions -fcxx-exceptions -emit-llvm -o /dev/null %s

extern "C" void yolk_pool_unwind() {
  @autoreleasepool {
    throw 17;
  }
}

// CHECK-LABEL: define dso_local void @yolk_pool_unwind()
// CHECK: call ptr @yolk_objc_pool_push_v1()
// CHECK: invoke void @__cxa_throw(
// CHECK: landingpad
// CHECK: call void @yolk_objc_pool_pop_v1(ptr
