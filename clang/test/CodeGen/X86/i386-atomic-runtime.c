// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -target-cpu i386 \
// RUN:   -DTEST_PRE486 -emit-llvm -o - %s | FileCheck %s --check-prefix=I386
// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -target-cpu i486 \
// RUN:   -DTEST_I486 -emit-llvm -o - %s | FileCheck %s --check-prefix=I486
// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -target-cpu i586 \
// RUN:   -DTEST_MODERN -emit-llvm -o - %s | FileCheck %s --check-prefix=MODERN
// RUN: %clang --target=i386-unknown-linux-gnu -march=i386 -S -o - %s \
// RUN:   | FileCheck %s --check-prefix=I386ASM
// RUN: %clang --target=i386-unknown-linux-gnu -march=i486 -S -o - %s \
// RUN:   | FileCheck %s --check-prefix=I486ASM
// RUN: %clang --target=i386-unknown-linux-gnu -march=i586 -S -o - %s \
// RUN:   | FileCheck %s --check-prefix=MODERNASM

#if defined(TEST_PRE486)
#if __CLANG_ATOMIC_INT_LOCK_FREE != 1
#error i386 must report runtime-backed integer atomics
#endif
#ifdef __GCC_HAVE_SYNC_COMPARE_AND_SWAP_4
#error i386 must not advertise compare-and-swap instructions
#endif
#elif defined(TEST_I486) || defined(TEST_MODERN)
#if __CLANG_ATOMIC_INT_LOCK_FREE != 2
#error i486 and later must retain always-lock-free integer atomics
#endif
#endif

int fetch_add(int *ptr, int value) {
  return __atomic_fetch_add(ptr, value, __ATOMIC_SEQ_CST);
}

_Bool compare_exchange(int *ptr, int *expected, int desired) {
  return __atomic_compare_exchange_n(ptr, expected, desired, 0,
                                     __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE);
}

_Bool int_always_lock_free(void) {
  return __atomic_always_lock_free(sizeof(int), 0);
}

// I386-LABEL: define{{.*}}i32 @fetch_add(
// The frontend preserves atomic IR; the backend expands it to a runtime call.
// I386: atomicrmw add ptr %{{.*}}, i32 %{{.*}} seq_cst, align 4
// I386-LABEL: define{{.*}}i1 @compare_exchange(
// I386: cmpxchg ptr %{{.*}}, i32 %{{.*}}, i32 %{{.*}} acq_rel acquire, align 4
// I386-LABEL: define{{.*}}i1 @int_always_lock_free()
// I386: ret i1 false

// I486-LABEL: define{{.*}}i32 @fetch_add(
// I486: atomicrmw add ptr %{{.*}}, i32 %{{.*}} seq_cst, align 4
// I486-LABEL: define{{.*}}i1 @compare_exchange(
// I486: cmpxchg ptr %{{.*}}, i32 %{{.*}}, i32 %{{.*}} acq_rel acquire, align 4
// I486-LABEL: define{{.*}}i1 @int_always_lock_free()
// I486: ret i1 true

// MODERN-LABEL: define{{.*}}i32 @fetch_add(
// MODERN: atomicrmw add ptr %{{.*}}, i32 %{{.*}} seq_cst, align 4
// MODERN-LABEL: define{{.*}}i1 @compare_exchange(
// MODERN: cmpxchg ptr %{{.*}}, i32 %{{.*}}, i32 %{{.*}} acq_rel acquire, align 4
// MODERN-LABEL: define{{.*}}i1 @int_always_lock_free()
// MODERN: ret i1 true

// I386ASM-LABEL: fetch_add:
// I386ASM: calll {{.*}}__atomic_fetch_add_4
// I386ASM-NOT: xaddl
// I386ASM-LABEL: compare_exchange:
// I386ASM: calll {{.*}}__atomic_compare_exchange_4
// I386ASM-NOT: cmpxchgl

// I486ASM-LABEL: fetch_add:
// I486ASM: lock xaddl
// I486ASM-LABEL: compare_exchange:
// I486ASM: lock cmpxchgl

// MODERNASM-LABEL: fetch_add:
// MODERNASM: lock xaddl
// MODERNASM-LABEL: compare_exchange:
// MODERNASM: lock cmpxchgl
