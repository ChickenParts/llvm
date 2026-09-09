// RUN: %clang_cc1 -emit-llvm -o - -triple x86_64-unknown-linux-gnu %s | FileCheck %s

typedef int v4i __attribute__((vector_size(16)));
typedef unsigned short u16_pair[2];

struct __attribute__((scalar_storage_order("big-endian"))) S {
  int i;
  float f;
  int *p;
  int arr[4];
  v4i v;
  int *ptrs[2];
  u16_pair words;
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

// Pointers retain the target's native representation. In particular, a
// segmented target must never reverse or exchange the offset and segment words.
// CHECK-LABEL: define dso_local ptr @load_ptr
// CHECK: getelementptr inbounds{{.*}} %struct.S, ptr {{.*}}, i32 0, i32 2
// CHECK: [[VAL:%.*]] = load ptr, ptr
// CHECK-NOT: llvm.bswap
// CHECK: ret ptr [[VAL]]
int *load_ptr(struct S *s) { return s->p; }

// CHECK-LABEL: define dso_local void @store_ptr
// CHECK: [[VAL:%.*]] = load ptr, ptr %x.addr
// CHECK-NOT: llvm.bswap
// CHECK: store ptr [[VAL]], ptr
void store_ptr(struct S *s, int *x) { s->p = x; }

// Vectors are also excluded by GCC's scalar_storage_order semantics.
// CHECK-LABEL: define dso_local <4 x i32> @load_vector
// CHECK: [[VAL:%.*]] = load <4 x i32>, ptr
// CHECK-NOT: llvm.bswap
// CHECK: ret <4 x i32> [[VAL]]
v4i load_vector(struct S *s) { return s->v; }

// Arrays whose ultimate element type is a pointer are unaffected.
// CHECK-LABEL: define dso_local ptr @load_ptr_array
// CHECK-NOT: llvm.bswap
// CHECK: [[ELEMENT:%.*]] = getelementptr inbounds [2 x ptr], ptr {{.*}}, i64 0, i64 {{.*}}
// CHECK-NOT: llvm.bswap
// CHECK: [[VAL:%.*]] = load ptr, ptr [[ELEMENT]]
// CHECK-NOT: llvm.bswap
// CHECK: ret ptr [[VAL]]
int *load_ptr_array(struct S *s, int i) { return s->ptrs[i]; }

// Typedef sugar must not hide an affected arithmetic array element.
// CHECK-LABEL: define{{.*}} i16 @load_typedef_array
// CHECK: [[VAL:%.*]] = load i16, ptr
// CHECK: [[SWAP:%.*]] = call i16 @llvm.bswap.i16(i16 [[VAL]])
// CHECK: ret i16 [[SWAP]]
unsigned short load_typedef_array(struct S *s, int i) { return s->words[i]; }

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

// Nested records keep their own storage order rather than inheriting the
// enclosing record's order.
// CHECK-LABEL: define dso_local i32 @load_nested
// CHECK: [[INNER:%.*]] = getelementptr inbounds nuw %struct.Outer, ptr {{.*}}, i32 0, i32 0
// CHECK: [[I:%.*]] = getelementptr inbounds nuw %struct.Inner, ptr [[INNER]], i32 0, i32 0
// CHECK: [[VAL:%.*]] = load i32, ptr [[I]]
// CHECK-NOT: bswap
// CHECK: ret i32 [[VAL]]
int load_nested(struct Outer *s) { return s->inner.i; }
