// RUN: %clang_cc1 -triple x86_64--windows -ffreestanding -fms-extensions \
// RUN:   -fms-compatibility -fms-compatibility-version=17.00 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=X86
// RUN: %clang_cc1 -triple aarch64-windows -ffreestanding -fms-extensions \
// RUN:   -fms-compatibility -fms-compatibility-version=17.00 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=AARCH64
// RUN: %clang_cc1 -triple wasm32-unknown-unknown -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=WASM

void *_AddressOfReturnAddress(void);

void *address(void) { return _AddressOfReturnAddress(); }

#if defined(__wasm__)
unsigned int wasm_first_target_builtin(void) {
  return __builtin_wasm_memory_size(0);
}
#endif

// X86-LABEL: define{{.*}} ptr @address()
// X86: call ptr @llvm.addressofreturnaddress.p0()

// AARCH64-LABEL: define{{.*}} ptr @address()
// AARCH64: call ptr @llvm.addressofreturnaddress.p0()

// WASM-LABEL: define{{.*}} i32 @wasm_first_target_builtin()
// WASM: call i32 @llvm.wasm.memory.size.i32(i32 0)
