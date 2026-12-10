// RUN: %clang_cc1 -triple vax-unknown-none-elf -std=c11 -emit-llvm -o - -Werror %s | FileCheck %s

_Static_assert(!__atomic_always_lock_free(4, 0),
               "inline loads and stores do not make all 32-bit atomics lock-free");

int load_relaxed(unsigned *ptr) {
  // CHECK-LABEL: define{{.*}} i32 @load_relaxed(
  // CHECK: load atomic i32, ptr %{{.*}} monotonic, align 4
  // CHECK-NOT: call
  return __atomic_load_n(ptr, __ATOMIC_RELAXED);
}

int load_acquire(unsigned *ptr) {
  // CHECK-LABEL: define{{.*}} i32 @load_acquire(
  // CHECK: load atomic i32, ptr %{{.*}} acquire, align 4
  // CHECK-NOT: call
  return __atomic_load_n(ptr, __ATOMIC_ACQUIRE);
}

unsigned load_relaxed_8(unsigned char *ptr) {
  // CHECK-LABEL: define{{.*}} i32 @load_relaxed_8(
  // CHECK: load atomic i8, ptr %{{.*}} monotonic, align 1
  // CHECK-NOT: call
  return __atomic_load_n(ptr, __ATOMIC_RELAXED);
}

unsigned load_acquire_16(unsigned short *ptr) {
  // CHECK-LABEL: define{{.*}} i32 @load_acquire_16(
  // CHECK: load atomic i16, ptr %{{.*}} acquire, align 2
  // CHECK-NOT: call
  return __atomic_load_n(ptr, __ATOMIC_ACQUIRE);
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Watomic-alignment"
void store_release(unsigned *ptr, unsigned value) {
  // CHECK-LABEL: define{{.*}} void @store_release(
  // CHECK: store atomic i32 %{{.*}}, ptr %{{.*}} release, align 4
  __atomic_store_n(ptr, value, __ATOMIC_RELEASE);
}

void store_relaxed_8(unsigned char *ptr, unsigned char value) {
  // CHECK-LABEL: define{{.*}} void @store_relaxed_8(
  // CHECK: store atomic i8 %{{.*}}, ptr %{{.*}} monotonic, align 1
  __atomic_store_n(ptr, value, __ATOMIC_RELAXED);
}

void store_seq_cst_16(unsigned short *ptr, unsigned short value) {
  // CHECK-LABEL: define{{.*}} void @store_seq_cst_16(
  // CHECK: store atomic i16 %{{.*}}, ptr %{{.*}} seq_cst, align 2
  __atomic_store_n(ptr, value, __ATOMIC_SEQ_CST);
}

unsigned fetch_add(unsigned *ptr, unsigned value) {
  // CHECK-LABEL: define{{.*}} i32 @fetch_add(
  // CHECK: atomicrmw add ptr %{{.*}}, i32 %{{.*}} monotonic, align 4
  return __atomic_fetch_add(ptr, value, __ATOMIC_RELAXED);
}

unsigned c11_load(_Atomic(unsigned) *ptr) {
  // CHECK-LABEL: define{{.*}} i32 @c11_load(
  // CHECK: load atomic i32, ptr %{{.*}} acquire, align 4
  // CHECK-NOT: call
  return __c11_atomic_load(ptr, __ATOMIC_ACQUIRE);
}

void c11_store(_Atomic(unsigned) *ptr, unsigned value) {
  // CHECK-LABEL: define{{.*}} void @c11_store(
  // CHECK: store atomic i32 %{{.*}}, ptr %{{.*}} release, align 4
  __c11_atomic_store(ptr, value, __ATOMIC_RELEASE);
}
#pragma clang diagnostic pop

unsigned c11_lvalue_load(_Atomic(unsigned) *ptr) {
  // CHECK-LABEL: define{{.*}} i32 @c11_lvalue_load(
  // CHECK: load atomic i32, ptr %{{.*}} seq_cst, align 4
  // CHECK-NOT: call
  return *ptr;
}

void c11_lvalue_store(_Atomic(unsigned) *ptr, unsigned value) {
  // CHECK-LABEL: define{{.*}} void @c11_lvalue_store(
  // CHECK: call void @__atomic_store
  *ptr = value;
}
