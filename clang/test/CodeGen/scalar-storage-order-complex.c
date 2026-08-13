// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -emit-llvm -O0 -o - %s | FileCheck %s

typedef float _Complex cfloat;
typedef int _Complex cint;

struct __attribute__((scalar_storage_order("big-endian"))) S {
  cfloat f;
  cint i;
};

// A complex object consists of two scalar components. Reverse scalar storage
// order byte-swaps each component independently; it does not exchange the real
// and imaginary components.

// CHECK-LABEL: define{{.*}} @load_float_complex(
// CHECK: load float
// CHECK: load float
// CHECK: call i32 @llvm.bswap.i32
// CHECK: call i32 @llvm.bswap.i32
// CHECK: ret
cfloat load_float_complex(struct S *s) { return s->f; }

// CHECK-LABEL: define{{.*}} @store_float_complex(
// CHECK: call i32 @llvm.bswap.i32
// CHECK: call i32 @llvm.bswap.i32
// CHECK: store float
// CHECK: store float
// CHECK: ret void
void store_float_complex(struct S *s, cfloat value) { s->f = value; }

// CHECK-LABEL: define{{.*}} @load_integer_complex(
// CHECK: load i32
// CHECK: load i32
// CHECK: call i32 @llvm.bswap.i32
// CHECK: call i32 @llvm.bswap.i32
// CHECK: ret
cint load_integer_complex(struct S *s) { return s->i; }

// CHECK-LABEL: define{{.*}} @store_integer_complex(
// CHECK: call i32 @llvm.bswap.i32
// CHECK: call i32 @llvm.bswap.i32
// CHECK: store i32
// CHECK: store i32
// CHECK: ret void
void store_integer_complex(struct S *s, cint value) { s->i = value; }
