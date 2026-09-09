// REQUIRES: native
// RUN: %clang -std=c11 -O0 %s -o %t.o0 && %t.o0
// RUN: %clang -std=c11 -O3 %s -o %t.o3 && %t.o3
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c11 -O0 -emit-llvm -o - %s | FileCheck %s --check-prefix=INLINE --implicit-check-not=atomicrmw
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -target-feature -cx16 -std=c11 -O0 -DWIDE -emit-llvm -o - %s | FileCheck %s --check-prefix=LIBCALL --implicit-check-not=atomicrmw

#if __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
#define REVERSE_ORDER __attribute__((scalar_storage_order("big-endian")))
#else
#define REVERSE_ORDER __attribute__((scalar_storage_order("little-endian")))
#endif

#ifdef WIDE

struct wide_state {
  _Atomic unsigned __int128 value;
} REVERSE_ORDER;

unsigned __int128 wide_add(struct wide_state *state) {
  return state->value += 1;
}

// LIBCALL-LABEL: define{{.*}} i128 @wide_add
// LIBCALL: call void @__atomic_load
// LIBCALL: call{{.*}} i1 @__atomic_compare_exchange

#else

struct state {
  _Atomic unsigned value;
  volatile _Atomic unsigned volatile_value;
} REVERSE_ORDER;

static struct state state = {1u, 100u};

__attribute__((noinline)) unsigned post_increment(void) {
  return state.value++;
}

__attribute__((noinline)) unsigned pre_increment(void) {
  return ++state.value;
}

__attribute__((noinline)) unsigned add_assign(void) {
  return state.value += 5u;
}

__attribute__((noinline)) unsigned sub_assign(void) {
  return state.value -= 2u;
}

__attribute__((noinline)) unsigned xor_assign(void) {
  return state.value ^= 3u;
}

__attribute__((noinline)) unsigned or_assign(void) {
  return state.value |= 0x20u;
}

__attribute__((noinline)) unsigned and_assign(void) {
  return state.value &= 0x1fu;
}

__attribute__((noinline)) unsigned assign_value(void) {
  return state.value = 0x11223344u;
}

__attribute__((noinline)) unsigned volatile_post_increment(void) {
  return state.volatile_value++;
}

__attribute__((noinline)) unsigned volatile_pre_increment(void) {
  return ++state.volatile_value;
}

// INLINE-LABEL: define{{.*}} i32 @post_increment
// INLINE: call i32 @llvm.bswap.i32
// INLINE: cmpxchg
// INLINE: [[FINAL_OLD:%.*]] = call i32 @llvm.bswap.i32
// INLINE: br i1 {{.*}}, label %atomic_cont, label %atomic_op
// INLINE: atomic_cont:
// INLINE-NEXT: ret i32 [[FINAL_OLD]]
// INLINE-LABEL: define{{.*}} i32 @add_assign
// INLINE: cmpxchg
// INLINE-LABEL: define{{.*}} i32 @volatile_post_increment
// INLINE: cmpxchg volatile

int main(void) {
  if (post_increment() != 1u || state.value != 2u)
    return 1;
  if (pre_increment() != 3u || state.value != 3u)
    return 2;
  if (add_assign() != 8u || state.value != 8u)
    return 3;
  if (sub_assign() != 6u || state.value != 6u)
    return 4;
  if (xor_assign() != 5u || state.value != 5u)
    return 5;
  if (or_assign() != 0x25u || state.value != 0x25u)
    return 6;
  if (and_assign() != 5u || state.value != 5u)
    return 7;
  if (assign_value() != 0x11223344u || state.value != 0x11223344u)
    return 8;

  if (volatile_post_increment() != 100u || state.volatile_value != 101u)
    return 9;
  if (volatile_pre_increment() != 102u || state.volatile_value != 102u)
    return 10;

  unsigned char bytes[sizeof(state)];
  __builtin_memcpy(bytes, &state, sizeof(state));
#if __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
  const unsigned char expected[4] = {0x11, 0x22, 0x33, 0x44};
#else
  const unsigned char expected[4] = {0x44, 0x33, 0x22, 0x11};
#endif
  if (__builtin_memcmp(bytes, expected, sizeof(expected)) != 0)
    return 11;

  return 0;
}

#endif
