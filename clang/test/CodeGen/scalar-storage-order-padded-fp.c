// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -emit-llvm -o - %s | FileCheck %s

struct __attribute__((scalar_storage_order("big-endian"))) PaddedFloat {
  long double value;
};

// CHECK-LABEL: define dso_local x86_fp80 @load_long_double
// CHECK: [[RAW:%.*]] = load x86_fp80, ptr
// CHECK: [[BITS:%.*]] = bitcast x86_fp80 [[RAW]] to i80
// CHECK: [[SWAP:%.*]] = call i80 @llvm.bswap.i80(i80 [[BITS]])
// CHECK: [[VALUE:%.*]] = bitcast i80 [[SWAP]] to x86_fp80
// CHECK-NOT: bitcast x86_fp80 {{.*}} to i128
// CHECK: ret x86_fp80 [[VALUE]]
long double load_long_double(struct PaddedFloat *s) { return s->value; }

// CHECK-LABEL: define dso_local void @store_long_double
// CHECK: [[RAW:%.*]] = load x86_fp80, ptr %value.addr
// CHECK: [[BITS:%.*]] = bitcast x86_fp80 [[RAW]] to i80
// CHECK: [[SWAP:%.*]] = call i80 @llvm.bswap.i80(i80 [[BITS]])
// CHECK: [[VALUE:%.*]] = bitcast i80 [[SWAP]] to x86_fp80
// CHECK-NOT: bitcast x86_fp80 {{.*}} to i128
// CHECK: store x86_fp80 [[VALUE]], ptr
void store_long_double(struct PaddedFloat *s, long double value) {
  s->value = value;
}
