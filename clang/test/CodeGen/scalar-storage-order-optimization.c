// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -O2 -emit-llvm -o - %s | FileCheck %s

struct __attribute__((scalar_storage_order("big-endian"))) BE {
  int a;
  int b;
};

// Aggregate assignment copies the object representation. It must not load the
// members logically and byte-swap them a second time, even when optimized.
// CHECK-LABEL: define{{.*}} void @copy_aggregate(
// CHECK-NOT: llvm.bswap
// CHECK: ret void
void copy_aggregate(struct BE *dst, const struct BE *src) { *dst = *src; }

// The same rule holds when an explicit builtin is scalarized or widened by the
// optimizer: memcpy is a representation barrier, not a field-value operation.
// CHECK-LABEL: define{{.*}} void @copy_builtin(
// CHECK-NOT: llvm.bswap
// CHECK: ret void
void copy_builtin(struct BE *dst, const struct BE *src) {
  __builtin_memcpy(dst, src, sizeof(*dst));
}

// Logical member accesses must retain their conversions after optimization.
// CHECK-LABEL: define{{.*}} i32 @sum_members(
// CHECK-COUNT-2: call i32 @llvm.bswap.i32
// CHECK: ret i32
int sum_members(const struct BE *value) { return value->a + value->b; }

union __attribute__((scalar_storage_order("big-endian"))) UBE {
  struct BE s;
  int words[2];
};

// Copying a union through a temporary also preserves its bytes; only selecting
// the scalar member applies the reverse-order conversion.
// CHECK-LABEL: define{{.*}} i32 @read_union_member(
// CHECK: call i32 @llvm.bswap.i32
// CHECK: ret i32
int read_union_member(const union UBE *value) {
  union UBE temporary = *value;
  return temporary.s.a;
}
