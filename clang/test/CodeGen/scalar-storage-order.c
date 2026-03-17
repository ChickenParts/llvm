// RUN: %clang_cc1 -emit-llvm -o - -triple x86_64-unknown-linux-gnu %s | FileCheck %s

struct __attribute__((scalar_storage_order("big-endian"))) S {
  int i;
  float f;
  int *p;
};

// CHECK-LABEL: define dso_local i32 @load_int
// CHECK: [[VAL:%.*]] = load i32, ptr
// CHECK: [[SWAP:%.*]] = call i32 @llvm.bswap.i32(i32 [[VAL]])
// CHECK: ret i32 [[SWAP]]
int load_int(struct S *s) { return s->i; }

// CHECK-LABEL: define dso_local void @store_int
// CHECK: [[VAL:%.*]] = load i32, ptr %x.addr
// CHECK: [[SWAP:%.*]] = call i32 @llvm.bswap.i32(i32 [[VAL]])
// CHECK: store i32 [[SWAP]], ptr
void store_int(struct S *s, int x) { s->i = x; }

// CHECK-LABEL: define dso_local float @load_float
// CHECK: [[VAL:%.*]] = load float, ptr
// CHECK: [[BC1:%.*]] = bitcast float [[VAL]] to i32
// CHECK: [[SWAP:%.*]] = call i32 @llvm.bswap.i32(i32 [[BC1]])
// CHECK: [[BC2:%.*]] = bitcast i32 [[SWAP]] to float
// CHECK: ret float [[BC2]]
float load_float(struct S *s) { return s->f; }

// CHECK-LABEL: define dso_local void @store_float
// CHECK: [[VAL:%.*]] = load float, ptr %x.addr
// CHECK: [[BC1:%.*]] = bitcast float [[VAL]] to i32
// CHECK: [[SWAP:%.*]] = call i32 @llvm.bswap.i32(i32 [[BC1]])
// CHECK: [[BC2:%.*]] = bitcast i32 [[SWAP]] to float
// CHECK: store float [[BC2]], ptr
void store_float(struct S *s, float x) { s->f = x; }

// CHECK-LABEL: define dso_local ptr @load_ptr
// CHECK: [[VAL:%.*]] = load ptr, ptr %p
// CHECK: [[PTR2INT:%.*]] = ptrtoint ptr [[VAL]] to i64
// CHECK: [[SWAP:%.*]] = call i64 @llvm.bswap.i64(i64 [[PTR2INT]])
// CHECK: [[INT2PTR:%.*]] = inttoptr i64 [[SWAP]] to ptr
// CHECK: ret ptr [[INT2PTR]]
int *load_ptr(struct S *s) { return s->p; }

// CHECK-LABEL: define dso_local void @store_ptr
// CHECK: [[VAL:%.*]] = load ptr, ptr %x.addr
// CHECK: [[PTR2INT:%.*]] = ptrtoint ptr [[VAL]] to i64
// CHECK: [[SWAP:%.*]] = call i64 @llvm.bswap.i64(i64 [[PTR2INT]])
// CHECK: [[INT2PTR:%.*]] = inttoptr i64 [[SWAP]] to ptr
// CHECK: store ptr [[INT2PTR]], ptr
void store_ptr(struct S *s, int *x) { s->p = x; }
