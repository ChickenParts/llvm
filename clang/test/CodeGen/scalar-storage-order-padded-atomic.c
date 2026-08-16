// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -O0 -emit-llvm -o - %s | FileCheck %s

// i386 long double occupies a 96-bit object but the target cannot issue an i96
// atomic operation. Reverse scalar storage order must therefore use the generic
// libatomic ABI for the complete object while retaining the 80-bit semantic
// value conversion.
struct __attribute__((scalar_storage_order("big-endian"))) PaddedAtomic {
  _Atomic(long double) value;
};

long double load_padded_atomic(struct PaddedAtomic *object) {
  return object->value;
}

// CHECK-LABEL: define{{.*}} x86_fp80 @load_padded_atomic(
// CHECK-NOT: load atomic i96
// CHECK: call void @__atomic_load(i32{{[^,]*}} 12, ptr{{[^,]*}}, ptr{{[^,]*}}, i32{{[^)]*}} 5)
// CHECK: [[RAW:%.*]] = load i96, ptr
// CHECK: [[UNPAD:%.*]] = lshr i96 [[RAW]], 16
// CHECK: [[VALUEBITS:%.*]] = trunc i96 [[UNPAD]] to i80
// CHECK: [[VALUE:%.*]] = bitcast i80 [[VALUEBITS]] to x86_fp80
// CHECK: [[BITS:%.*]] = bitcast x86_fp80 [[VALUE]] to i80
// CHECK: [[SWAPPED:%.*]] = call i80 @llvm.bswap.i80(i80 [[BITS]])
// CHECK: bitcast i80 [[SWAPPED]] to x86_fp80

void store_padded_atomic(struct PaddedAtomic *object, long double value) {
  object->value = value;
}

// CHECK-LABEL: define{{.*}} void @store_padded_atomic(
// CHECK-NOT: store atomic i96
// CHECK: [[INPUTBITS:%.*]] = bitcast x86_fp80 %{{.*}} to i80
// CHECK: [[SWAPPED:%.*]] = call i80 @llvm.bswap.i80(i80 [[INPUTBITS]])
// CHECK: [[SWAPPEDVALUE:%.*]] = bitcast i80 [[SWAPPED]] to x86_fp80
// CHECK: [[STOREBITS:%.*]] = bitcast x86_fp80 [[SWAPPEDVALUE]] to i80
// CHECK: [[EXTENDED:%.*]] = zext i80 [[STOREBITS]] to i96
// CHECK: [[PADDED:%.*]] = shl i96 [[EXTENDED]], 16
// CHECK: store i96 [[PADDED]], ptr
// CHECK: call void @__atomic_store(i32{{[^,]*}} 12, ptr{{[^,]*}}, ptr{{[^,]*}}, i32{{[^)]*}} 5)
