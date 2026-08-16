// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c11 -O0 -emit-llvm -o - %s | FileCheck %s --check-prefix=INT
// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c11 -O0 -emit-llvm -o - %s | FileCheck %s --check-prefix=PAD

struct __attribute__((scalar_storage_order("big-endian"))) AtomicInteger {
  _Atomic(unsigned int) value;
};

unsigned int post_increment(struct AtomicInteger *object) {
  return object->value++;
}

// INT-LABEL: define{{.*}} i32 @post_increment(
// INT: [[RAW:%.*]] = load atomic i32, ptr {{.*}} seq_cst
// INT: [[LOGICAL:%.*]] = call i32 @llvm.bswap.i32(i32 [[RAW]])
// INT: [[UPDATED:%.*]] = add i32 [[LOGICAL]], 1
// INT: [[ENCODED:%.*]] = call i32 @llvm.bswap.i32(i32 [[UPDATED]])
// INT: cmpxchg ptr {{.*}}, i32 {{.*}}, i32 [[ENCODED]] seq_cst seq_cst

unsigned int add_assign(struct AtomicInteger *object) {
  return (object->value += 3);
}

// INT-LABEL: define{{.*}} i32 @add_assign(
// INT: [[RAW:%.*]] = load atomic i32, ptr {{.*}} seq_cst
// INT: [[LOGICAL:%.*]] = call i32 @llvm.bswap.i32(i32 [[RAW]])
// INT: [[UPDATED:%.*]] = add i32 [[LOGICAL]], 3
// INT: [[ENCODED:%.*]] = call i32 @llvm.bswap.i32(i32 [[UPDATED]])
// INT: cmpxchg ptr {{.*}}, i32 {{.*}}, i32 [[ENCODED]] seq_cst seq_cst

struct __attribute__((scalar_storage_order("big-endian"))) PaddedAtomic {
  _Atomic(long double) value;
};

long double add_padded(struct PaddedAtomic *object) {
  return (object->value += 1.0L);
}

// PAD-LABEL: define{{.*}} x86_fp80 @add_padded(
// PAD-NOT: load atomic i96
// PAD-NOT: cmpxchg ptr {{.*}} i96
// PAD: call void @__atomic_load(i32{{[^,]*}} 12,
// PAD: [[RAW:%.*]] = load i96, ptr
// PAD: [[UNPAD:%.*]] = lshr i96 [[RAW]], 16
// PAD: [[VALUEBITS:%.*]] = trunc i96 [[UNPAD]] to i80
// PAD: [[VALUE:%.*]] = bitcast i80 [[VALUEBITS]] to x86_fp80
// PAD: [[LOGICALBITS:%.*]] = bitcast x86_fp80 [[VALUE]] to i80
// PAD: [[LOGICALSWAP:%.*]] = call i80 @llvm.bswap.i80(i80 [[LOGICALBITS]])
// PAD: fadd x86_fp80
// PAD: call i80 @llvm.bswap.i80
// PAD: call i1 @__atomic_compare_exchange(i32{{[^,]*}} 12,
