// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -emit-llvm -o - %s | FileCheck %s

struct __attribute__((scalar_storage_order("big-endian"))) BitInts {
  unsigned _BitInt(24) u24;
  _BitInt(40) s40;
};

// CHECK-LABEL: define dso_local zeroext i24 @load_u24
// CHECK: [[RAW:%.*]] = load i32, ptr
// CHECK: [[VALUE:%.*]] = trunc i32 [[RAW]] to i24
// CHECK: [[SWAP:%.*]] = call i24 @llvm.bswap.i24(i24 [[VALUE]])
// CHECK-NOT: llvm.bswap.i32
// CHECK: ret i24 [[SWAP]]
unsigned _BitInt(24) load_u24(struct BitInts *s) { return s->u24; }

// CHECK-LABEL: define dso_local void @store_u24
// CHECK: [[VALUE:%.*]] = trunc i32 {{.*}} to i24
// CHECK: [[SWAP:%.*]] = call i24 @llvm.bswap.i24(i24 [[VALUE]])
// CHECK: [[MEM:%.*]] = zext i24 [[SWAP]] to i32
// CHECK-NOT: llvm.bswap.i32
// CHECK: store i32 [[MEM]], ptr
void store_u24(struct BitInts *s, unsigned _BitInt(24) value) {
  s->u24 = value;
}

// CHECK-LABEL: define dso_local i64 @load_s40
// CHECK: [[RAW:%.*]] = load i64, ptr
// CHECK: [[VALUE:%.*]] = trunc i64 [[RAW]] to i40
// CHECK: [[SWAP:%.*]] = call i40 @llvm.bswap.i40(i40 [[VALUE]])
// CHECK-NOT: llvm.bswap.i64
// CHECK: zext i40 [[SWAP]] to i64
_BitInt(40) load_s40(struct BitInts *s) { return s->s40; }

// CHECK-LABEL: define dso_local void @store_s40
// CHECK: [[VALUE:%.*]] = trunc i64 {{.*}} to i40
// CHECK: [[SWAP:%.*]] = call i40 @llvm.bswap.i40(i40 [[VALUE]])
// CHECK: [[MEM:%.*]] = sext i40 [[SWAP]] to i64
// CHECK-NOT: llvm.bswap.i64
// CHECK: store i64 [[MEM]], ptr
void store_s40(struct BitInts *s, _BitInt(40) value) { s->s40 = value; }
