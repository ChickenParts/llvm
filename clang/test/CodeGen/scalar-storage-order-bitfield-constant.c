// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -O2 -emit-llvm -o - %s | FileCheck %s

struct __attribute__((scalar_storage_order("big-endian"), packed)) R2 {
  unsigned S1 : 2;
  unsigned I  : 32;
  unsigned S2 : 2;
  unsigned A1 : 9;
  unsigned A2 : 9;
  unsigned A3 : 9;
  unsigned B  : 1;
};

_Static_assert(sizeof(struct R2) == 8, "unexpected packed bit-field size");

static const struct R2 My_R2 = {
    2, 0x12345678, 1, 0xAB, 0xCD, 0xEF, 1};

// This value is the x86-64 integer interpretation of GCC's established byte
// representation: 84 8d 15 9e 15 5b 35 df.
// CHECK-LABEL: define dso_local i64 @read_static_initializer
// CHECK: ret i64 -2362882281081303676
unsigned long long read_static_initializer(void) {
  unsigned long long Raw;
  __builtin_memcpy(&Raw, &My_R2, sizeof(Raw));
  return Raw;
}

// Exercise the run-time read/modify/write path with the same cross-byte field
// layout. Optimisation should fold the finished object to the identical bytes.
// CHECK-LABEL: define dso_local i64 @build_with_field_stores
// CHECK: ret i64 -2362882281081303676
unsigned long long build_with_field_stores(void) {
  struct R2 Local = {0};
  Local.S1 = 2;
  Local.I = 0x12345678;
  Local.S2 = 1;
  Local.A1 = 0xAB;
  Local.A2 = 0xCD;
  Local.A3 = 0xEF;
  Local.B = 1;

  unsigned long long Raw;
  __builtin_memcpy(&Raw, &Local, sizeof(Raw));
  return Raw;
}

// Loads must recover the original source values from the same static bytes.
// CHECK-LABEL: define dso_local i32 @sum_static_fields
// CHECK: ret i32 305420515
unsigned sum_static_fields(void) {
  return My_R2.S1 + My_R2.I + My_R2.S2 + My_R2.A1 + My_R2.A2 +
         My_R2.A3 + My_R2.B;
}
