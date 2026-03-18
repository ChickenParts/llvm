// RUN: %clang_cc1 -emit-llvm -o - -triple x86_64-unknown-linux-gnu %s | FileCheck %s

struct __attribute__((scalar_storage_order("big-endian"))) S {
  int i;
  float f;
  int *p;
  int arr[4];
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

struct __attribute__((scalar_storage_order("big-endian"))) BF {
  unsigned int a : 1;
  unsigned int b : 7;
  unsigned int c : 24;
};

// CHECK-LABEL: define dso_local i32 @load_bf_a
// CHECK: [[LOAD:%.*]] = load i32, ptr {{.*}}, align 4
// CHECK: [[SWAP:%.*]] = call i32 @llvm.bswap.i32(i32 [[LOAD]])
// CHECK: [[SHR:%.*]] = lshr i32 [[SWAP]], 31
// CHECK: ret i32 [[SHR]]
unsigned int load_bf_a(struct BF *s) { return s->a; }

// CHECK-LABEL: define dso_local void @store_bf_a
// CHECK: [[X:%.*]] = load i32, ptr %x.addr
// CHECK: [[PTR:%.*]] = load ptr, ptr %s.addr
// CHECK: [[BF_LOAD:%.*]] = load i32, ptr [[PTR]]
// CHECK: [[SWAP1:%.*]] = call i32 @llvm.bswap.i32(i32 [[BF_LOAD]])
// CHECK: [[VAL:%.*]] = and i32 [[X]], 1
// CHECK: [[SHL:%.*]] = shl i32 [[VAL]], 31
// CHECK: [[CLEAR:%.*]] = and i32 [[SWAP1]], 2147483647
// CHECK: [[SET:%.*]] = or i32 [[CLEAR]], [[SHL]]
// CHECK: [[SWAP2:%.*]] = call i32 @llvm.bswap.i32(i32 [[SET]])
// CHECK: store i32 [[SWAP2]], ptr [[PTR]]
void store_bf_a(struct BF *s, unsigned int x) { s->a = x; }

// CHECK-LABEL: define dso_local i32 @load_bf_c
// CHECK: [[LOAD:%.*]] = load i32, ptr {{.*}}, align 4
// CHECK: [[SWAP:%.*]] = call i32 @llvm.bswap.i32(i32 [[LOAD]])
// CHECK: [[AND:%.*]] = and i32 [[SWAP]], 16777215
// CHECK: ret i32 [[AND]]
unsigned int load_bf_c(struct BF *s) { return s->c; }

// CHECK-LABEL: define dso_local i32 @load_arr
// CHECK: [[PTR:%.*]] = getelementptr inbounds nuw %struct.S, ptr {{.*}}, i32 0, i32 3
// CHECK: [[IDX:%.*]] = getelementptr inbounds [4 x i32], ptr [[PTR]], i64 0, i64 {{.*}}
// CHECK: [[VAL:%.*]] = load i32, ptr [[IDX]]
// CHECK: [[SWAP:%.*]] = call i32 @llvm.bswap.i32(i32 [[VAL]])
// CHECK: ret i32 [[SWAP]]
int load_arr(struct S *s, int i) { return s->arr[i]; }

struct __attribute__((scalar_storage_order("big-endian"))) Outer {
  struct Inner { int i; } inner;
};

// CHECK-LABEL: define dso_local i32 @load_nested
// CHECK: [[INNER:%.*]] = getelementptr inbounds nuw %struct.Outer, ptr {{.*}}, i32 0, i32 0
// CHECK: [[I:%.*]] = getelementptr inbounds nuw %struct.Inner, ptr [[INNER]], i32 0, i32 0
// CHECK: [[VAL:%.*]] = load i32, ptr [[I]]
// CHECK-NOT: bswap
// CHECK: ret i32 [[VAL]]
int load_nested(struct Outer *s) { return s->inner.i; }



