// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -emit-llvm -o - %s | FileCheck %s

struct __attribute__((scalar_storage_order("big-endian"))) BitInts {
  unsigned _BitInt(20) u20;
  unsigned _BitInt(24) u24;
  _BitInt(24) s24;
  _BitInt(40) s40;
};

// A partial-width integer reverses its complete scalar storage mode. The
// declared precision is restored only after the storage-width byte swap.
// CHECK-LABEL: define dso_local zeroext i20 @load_u20
// CHECK: [[RAW:%.*]] = load i32, ptr
// CHECK: [[VALUE:%.*]] = trunc i32 [[RAW]] to i20
// CHECK: [[WIDE:%.*]] = zext i20 [[VALUE]] to i32
// CHECK: [[SWAP:%.*]] = call i32 @llvm.bswap.i32(i32 [[WIDE]])
// CHECK: [[NARROW:%.*]] = trunc i32 [[SWAP]] to i20
// CHECK: ret i20 [[NARROW]]
unsigned _BitInt(20) load_u20(struct BitInts *s) { return s->u20; }

// CHECK-LABEL: define dso_local void @store_u20
// CHECK: [[VALUE:%.*]] = trunc i32 {{.*}} to i20
// CHECK: [[WIDE:%.*]] = zext i20 [[VALUE]] to i32
// CHECK: [[SWAP:%.*]] = call i32 @llvm.bswap.i32(i32 [[WIDE]])
// CHECK: [[NARROW:%.*]] = trunc i32 [[SWAP]] to i20
// CHECK: [[MEM:%.*]] = zext i20 [[NARROW]] to i32
// CHECK: store i32 [[MEM]], ptr
void store_u20(struct BitInts *s, unsigned _BitInt(20) value) {
  s->u20 = value;
}

// CHECK-LABEL: define dso_local zeroext i24 @load_u24
// CHECK: [[RAW:%.*]] = load i32, ptr
// CHECK: [[VALUE:%.*]] = trunc i32 [[RAW]] to i24
// CHECK: [[WIDE:%.*]] = zext i24 [[VALUE]] to i32
// CHECK: [[SWAP:%.*]] = call i32 @llvm.bswap.i32(i32 [[WIDE]])
// CHECK-NOT: llvm.bswap.i24
// CHECK: [[NARROW:%.*]] = trunc i32 [[SWAP]] to i24
// CHECK: ret i24 [[NARROW]]
unsigned _BitInt(24) load_u24(struct BitInts *s) { return s->u24; }

// CHECK-LABEL: define dso_local void @store_u24
// CHECK: [[VALUE:%.*]] = trunc i32 {{.*}} to i24
// CHECK: [[WIDE:%.*]] = zext i24 [[VALUE]] to i32
// CHECK: [[SWAP:%.*]] = call i32 @llvm.bswap.i32(i32 [[WIDE]])
// CHECK: [[NARROW:%.*]] = trunc i32 [[SWAP]] to i24
// CHECK: [[MEM:%.*]] = zext i24 [[NARROW]] to i32
// CHECK-NOT: llvm.bswap.i24
// CHECK: store i32 [[MEM]], ptr
void store_u24(struct BitInts *s, unsigned _BitInt(24) value) {
  s->u24 = value;
}

// Signed values must sign-extend into their storage padding before reversing
// the storage mode, matching ordinary memory lowering and GCC.
// CHECK-LABEL: define dso_local signext i24 @load_s24
// CHECK: [[RAW:%.*]] = load i32, ptr
// CHECK: [[VALUE:%.*]] = trunc i32 [[RAW]] to i24
// CHECK: [[WIDE:%.*]] = sext i24 [[VALUE]] to i32
// CHECK: [[SWAP:%.*]] = call i32 @llvm.bswap.i32(i32 [[WIDE]])
// CHECK: [[NARROW:%.*]] = trunc i32 [[SWAP]] to i24
// CHECK: ret i24 [[NARROW]]
_BitInt(24) load_s24(struct BitInts *s) { return s->s24; }

// CHECK-LABEL: define dso_local void @store_s24
// CHECK: [[VALUE:%.*]] = trunc i32 {{.*}} to i24
// CHECK: [[WIDE:%.*]] = sext i24 [[VALUE]] to i32
// CHECK: [[SWAP:%.*]] = call i32 @llvm.bswap.i32(i32 [[WIDE]])
// CHECK: [[NARROW:%.*]] = trunc i32 [[SWAP]] to i24
// CHECK: [[MEM:%.*]] = sext i24 [[NARROW]] to i32
// CHECK: store i32 [[MEM]], ptr
void store_s24(struct BitInts *s, _BitInt(24) value) { s->s24 = value; }

// CHECK-LABEL: define dso_local i64 @load_s40
// CHECK: [[RAW:%.*]] = load i64, ptr
// CHECK: [[VALUE:%.*]] = trunc i64 [[RAW]] to i40
// CHECK: [[WIDE:%.*]] = sext i40 [[VALUE]] to i64
// CHECK: [[SWAP:%.*]] = call i64 @llvm.bswap.i64(i64 [[WIDE]])
// CHECK-NOT: llvm.bswap.i40
// CHECK: [[NARROW:%.*]] = trunc i64 [[SWAP]] to i40
_BitInt(40) load_s40(struct BitInts *s) { return s->s40; }

// CHECK-LABEL: define dso_local void @store_s40
// CHECK: [[VALUE:%.*]] = trunc i64 {{.*}} to i40
// CHECK: [[WIDE:%.*]] = sext i40 [[VALUE]] to i64
// CHECK: [[SWAP:%.*]] = call i64 @llvm.bswap.i64(i64 [[WIDE]])
// CHECK: [[NARROW:%.*]] = trunc i64 [[SWAP]] to i40
// CHECK: [[MEM:%.*]] = sext i40 [[NARROW]] to i64
// CHECK-NOT: llvm.bswap.i40
// CHECK: store i64 [[MEM]], ptr
void store_s40(struct BitInts *s, _BitInt(40) value) { s->s40 = value; }
