// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -emit-llvm -o - %s | FileCheck %s

struct __attribute__((scalar_storage_order("big-endian"))) PaddedFloat {
  long double value;
};

// x86_fp80 has an 80-bit SSA value but a 128-bit C object representation.
// scalar_storage_order reverses all 16 object bytes, including padding.
// CHECK-LABEL: define dso_local x86_fp80 @load_long_double
// CHECK: [[OBJECT:%.*]] = load i128, ptr
// CHECK: [[UNPAD:%.*]] = lshr i128 [[OBJECT]], 48
// CHECK: [[RAW:%.*]] = trunc i128 [[UNPAD]] to i80
// CHECK: [[SWAP:%.*]] = call i80 @llvm.bswap.i80(i80 [[RAW]])
// CHECK: [[VALUE:%.*]] = bitcast i80 [[SWAP]] to x86_fp80
// CHECK: ret x86_fp80 [[VALUE]]
long double load_long_double(struct PaddedFloat *s) { return s->value; }

// CHECK-LABEL: define dso_local void @store_long_double
// CHECK: [[INPUT:%.*]] = load x86_fp80, ptr %value.addr
// CHECK: [[BITS:%.*]] = bitcast x86_fp80 [[INPUT]] to i80
// CHECK: [[SWAPPED:%.*]] = call i80 @llvm.bswap.i80(i80 [[BITS]])
// CHECK: [[EXTENDED:%.*]] = zext i80 [[SWAPPED]] to i128
// CHECK: [[PADDED:%.*]] = shl i128 [[EXTENDED]], 48
// CHECK: store i128 [[PADDED]], ptr
void store_long_double(struct PaddedFloat *s, long double value) {
  s->value = value;
}

_Atomic(struct PaddedFloat) atomic_object;

// Exercise the padded scalar through a volatile aggregate as well. The object
// load must remain volatile while still using the full storage width.
// CHECK-LABEL: define dso_local x86_fp80 @load_volatile_long_double
// CHECK: load volatile i128, ptr
// CHECK: call i80 @llvm.bswap.i80
long double load_volatile_long_double(volatile struct PaddedFloat *s) {
  return s->value;
}
