// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -emit-llvm -o - %s | FileCheck %s

typedef int int_pair[2];
typedef int v2i __attribute__((vector_size(8)));

struct __attribute__((scalar_storage_order("big-endian"))) ScalarConstant {
  unsigned int value;
};
struct ScalarConstant scalar_constant = {0x12345678U};
// CHECK: @scalar_constant ={{.*}} global %struct.ScalarConstant { i32 2018915346 }

struct __attribute__((scalar_storage_order("big-endian"))) ArrayConstant {
  unsigned short value[2][2];
};
struct ArrayConstant array_constant = {
    {{0x1122, 0x3344}, {0x5566, 0x6677}}};
// CHECK: @array_constant ={{.*}} global %struct.ArrayConstant { [2 x [2 x i16]] {{\[}}[2 x i16] [i16 8721, i16 17459], [2 x i16] [i16 26197, i16 30566]] }

struct __attribute__((scalar_storage_order("big-endian")))
    TypedefArrayConstant {
  int_pair value;
};
struct TypedefArrayConstant typedef_array_constant = {{0x10203040,
                                                        0x11223344}};
// CHECK: @typedef_array_constant ={{.*}} global %struct.TypedefArrayConstant { [2 x i32] [i32 1076895760, i32 1144201745] }

struct __attribute__((scalar_storage_order("big-endian"))) ComplexConstant {
  int _Complex value;
};
struct ComplexConstant complex_constant = {0x10203040 + 0x11223344i};
// CHECK: @complex_constant ={{.*}} global %struct.ComplexConstant { { i32, i32 } { i32 1076895760, i32 1144201745 } }

struct __attribute__((scalar_storage_order("big-endian"))) AtomicConstant {
  _Atomic(unsigned int) value;
};
struct AtomicConstant atomic_constant = {0x01020304U};
// CHECK: @atomic_constant ={{.*}} global %struct.AtomicConstant { i32 67305985 }

struct NativeConstant {
  unsigned int value;
};
struct __attribute__((scalar_storage_order("big-endian"))) NestedConstant {
  struct NativeConstant nested;
  int *pointer;
  int *pointers[2];
  v2i vector;
};
struct NestedConstant nested_constant = {
    {0x12345678U}, 0, {0, 0}, {1, 2}};
// CHECK: @nested_constant ={{.*}} global { %struct.NativeConstant, [4 x i8], ptr, [2 x ptr], <2 x i32> } { %struct.NativeConstant { i32 305419896 }, [4 x i8] zeroinitializer, ptr null, [2 x ptr] zeroinitializer, <2 x i32> <i32 1, i32 2> }

// Partial-width _BitInt values reverse their complete scalar storage modes.
// This includes the ordinary sign/zero-extension padding, so 20-/24-bit values
// use 32-bit storage and 40-bit values use 64-bit storage.
struct __attribute__((scalar_storage_order("big-endian"))) ExtendedConstant {
  unsigned _BitInt(20) u20;
  unsigned _BitInt(24) u24;
  _BitInt(24) s24;
  unsigned _BitInt(40) u40;
  _BitInt(40) s40;
  long double long_double_value;
};
struct ExtendedConstant extended_constant = {
    0x12345, 0x010203, -2, 0x0102030405, -2, 1.0L};
// x86_fp80 occupies a 128-bit C object. The expected integer is the complete
// little-endian object after all sixteen bytes have been reversed:
// 00 00 00 00 00 00 3f ff 80 00 00 00 00 00 00 00.
// CHECK: @extended_constant ={{.*}} i32 1159921920, i32 50462976, i32 -16777217, [4 x i8] zeroinitializer, i64 361417177238077440, i64 -72057594037927937, i128 2379575660838027001856
