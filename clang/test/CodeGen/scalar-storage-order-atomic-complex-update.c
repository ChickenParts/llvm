// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c11 -O0 -emit-llvm -o - %s | FileCheck %s

struct __attribute__((scalar_storage_order("big-endian"))) AtomicComplex {
  _Atomic(unsigned int _Complex) value;
};

unsigned int _Complex add_atomic_complex(
    struct AtomicComplex *object, unsigned int _Complex rhs) {
  return object->value += rhs;
}

unsigned int _Complex multiply_atomic_complex(
    struct AtomicComplex *object, unsigned int _Complex rhs) {
  return object->value *= rhs;
}

// A reverse-order atomic complex update is one raw compare-exchange loop. Real
// and imaginary words are decoded and encoded independently; they are not
// swapped as a single 64-bit scalar and there is no racy atomic-store fallback.
// CHECK-LABEL: define{{.*}} @add_atomic_complex(
// CHECK: load atomic i64
// CHECK: call i32 @llvm.bswap.i32
// CHECK: call i32 @llvm.bswap.i32
// CHECK: add i32
// CHECK: add i32
// CHECK: call i32 @llvm.bswap.i32
// CHECK: call i32 @llvm.bswap.i32
// CHECK: cmpxchg ptr
// CHECK-NOT: __atomic_store

// CHECK-LABEL: define{{.*}} @multiply_atomic_complex(
// CHECK: load atomic i64
// CHECK: call i32 @llvm.bswap.i32
// CHECK: call i32 @llvm.bswap.i32
// CHECK: mul i32
// CHECK: sub i32
// CHECK: add i32
// CHECK: call i32 @llvm.bswap.i32
// CHECK: call i32 @llvm.bswap.i32
// CHECK: cmpxchg ptr
// CHECK-NOT: __atomic_store
