// RUN: %clang_cc1 -triple powerpc64-unknown-linux-gnu -O2 -emit-llvm -o - %s | FileCheck %s

struct __attribute__((scalar_storage_order("little-endian"), packed)) LE {
  unsigned X : 9;
  unsigned Y : 7;
};

_Static_assert(sizeof(struct LE) == 2, "unexpected packed bit-field size");

static const struct LE Static = {0x12B, 0x35};

// Little-endian scalar storage is represented by bytes 2b 6b. A big-endian
// target reading those two bytes as an unsigned short observes 0x2b6b.
// CHECK-LABEL: define dso_local i32 @read_static_initializer
// CHECK: ret i32 11115
unsigned read_static_initializer(void) {
  unsigned short Raw;
  __builtin_memcpy(&Raw, &Static, sizeof(Raw));
  return Raw;
}

// CHECK-LABEL: define dso_local i32 @build_with_field_stores
// CHECK: ret i32 11115
unsigned build_with_field_stores(void) {
  struct LE Local = {0};
  Local.X = 0x12B;
  Local.Y = 0x35;

  unsigned short Raw;
  __builtin_memcpy(&Raw, &Local, sizeof(Raw));
  return Raw;
}

// CHECK-LABEL: define dso_local i32 @sum_static_fields
// CHECK: ret i32 352
unsigned sum_static_fields(void) { return Static.X + Static.Y; }
