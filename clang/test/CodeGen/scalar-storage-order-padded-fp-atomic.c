// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -emit-llvm -o - %s | FileCheck %s

struct __attribute__((scalar_storage_order("big-endian"))) AtomicPaddedFloat {
  _Atomic(long double) value;
};

// i386 long double has an 80-bit SSA value in a 96-bit object. A 96-bit
// atomic is not a native LLVM atomic width, so reverse-order access must use
// the generic __atomic_* ABI rather than attaching `atomic` to load/store i96.
// CHECK-LABEL: define dso_local x86_fp80 @load_atomic_long_double
// CHECK: call void @__atomic_load(i32{{.*}}12, ptr{{.*}}, ptr{{.*}}, i32{{.*}}5)
// CHECK: [[OBJECT:%.*]] = load i96, ptr
// CHECK: [[UNPAD:%.*]] = lshr i96 [[OBJECT]], 16
// CHECK: [[RAW:%.*]] = trunc i96 [[UNPAD]] to i80
// CHECK: [[AS_FP:%.*]] = bitcast i80 [[RAW]] to x86_fp80
// CHECK: [[AS_INT:%.*]] = bitcast x86_fp80 [[AS_FP]] to i80
// CHECK: [[SWAP:%.*]] = call i80 @llvm.bswap.i80(i80 [[AS_INT]])
// CHECK: [[VALUE:%.*]] = bitcast i80 [[SWAP]] to x86_fp80
// CHECK: ret x86_fp80 [[VALUE]]
long double load_atomic_long_double(struct AtomicPaddedFloat *s) {
  return s->value;
}

// CHECK-LABEL: define dso_local void @store_atomic_long_double
// CHECK: [[BITS:%.*]] = bitcast x86_fp80 {{.*}} to i80
// CHECK: [[SWAPPED:%.*]] = call i80 @llvm.bswap.i80(i80 [[BITS]])
// CHECK: [[AS_FP:%.*]] = bitcast i80 [[SWAPPED]] to x86_fp80
// CHECK: [[AS_INT:%.*]] = bitcast x86_fp80 [[AS_FP]] to i80
// CHECK: [[EXTENDED:%.*]] = zext i80 [[AS_INT]] to i96
// CHECK: [[PADDED:%.*]] = shl i96 [[EXTENDED]], 16
// CHECK: store i96 [[PADDED]], ptr
// CHECK: call void @__atomic_store(i32{{.*}}12, ptr{{.*}}, ptr{{.*}}, i32{{.*}}5)
void store_atomic_long_double(struct AtomicPaddedFloat *s, long double value) {
  s->value = value;
}

// CHECK-NOT: load atomic i96
// CHECK-NOT: store atomic i96
