// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -emit-llvm \
// RUN:   -fsanitize=enum -o - %s | FileCheck %s

// Reverse-order enum loads must be decoded before UBSan evaluates the enum
// range. The raw memory value must not receive native enum range metadata.
enum E { E0 = 0, E1 = 1 };

struct __attribute__((scalar_storage_order("big-endian"))) S {
  enum E value;
  _Atomic(enum E) atomic_value;
};

// CHECK-LABEL: define{{.*}} i32 @load_value
// CHECK: [[RAW:%.*]] = load i32, ptr
// CHECK-NOT: !range
// CHECK: [[LOGICAL:%.*]] = call i32 @llvm.bswap.i32(i32 [[RAW]])
// CHECK: call void @__ubsan_handle_load_invalid_value
// CHECK: ret i32 [[LOGICAL]]
enum E load_value(struct S *s) { return s->value; }

// The same ordering is required for an atomic load: validate the decoded
// source-language value, never the target-endian raw object bits.
// CHECK-LABEL: define{{.*}} i32 @load_atomic_value
// CHECK: [[ATOMIC_RAW:%.*]] = load atomic i32, ptr {{.*}} seq_cst
// CHECK-NOT: !range
// CHECK: [[ATOMIC_LOGICAL:%.*]] = call i32 @llvm.bswap.i32(i32 [[ATOMIC_RAW]])
// CHECK: call void @__ubsan_handle_load_invalid_value
// CHECK: ret i32 [[ATOMIC_LOGICAL]]
enum E load_atomic_value(struct S *s) { return s->atomic_value; }
