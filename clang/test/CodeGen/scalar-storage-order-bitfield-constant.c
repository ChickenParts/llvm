// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -emit-llvm -o - %s | FileCheck %s

// Exercise a reverse-order bit-field that crosses a byte boundary. The logical
// storage word is 0xABCD1234; on a little-endian target its physical i32
// initializer is 0x3412CDAB. Remapping only the field's first byte cannot
// produce this representation.
struct __attribute__((scalar_storage_order("big-endian"))) CrossByte {
  unsigned a : 4;
  unsigned b : 12;
  unsigned c : 16;
};

struct CrossByte cross_byte = {0xA, 0xBCD, 0x1234};

// CHECK: @cross_byte ={{.*}} global { i8, i8, i8, i8 } { i8 -85, i8 -51, i8 18, i8 52 }

// Also cover a field occupying three complete bytes after two fields share the
// leading byte. This caught the original out-of-range contiguous write.
struct __attribute__((scalar_storage_order("big-endian"))) WideField {
  unsigned a : 1;
  unsigned b : 7;
  unsigned c : 24;
};

struct WideField wide_field = {1, 0x12, 0x345678};

// Physical bytes remain 92 34 56 78; the IR represents them individually.
// CHECK: @wide_field ={{.*}} global { i8, i8, i8, i8 } { i8 -110, i8 52, i8 86, i8 120 }
