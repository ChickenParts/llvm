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
// CHECK: @array_constant ={{.*}} global %struct.ArrayConstant { [2 x [2 x i16]] [[2 x i16] [i16 8721, i16 17459], [2 x i16] [i16 26197, i16 30566]] }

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
// CHECK: @nested_constant ={{.*}} global %struct.NestedConstant { %struct.NativeConstant { i32 305419896 }, ptr null, [2 x ptr] zeroinitializer, <2 x i32> <i32 1, i32 2> }

// Exercise scalar representations that are not plain iN/float constants.
// _BitInt(40) has 40 value bits in a padded 64-bit memory object: reverse the
// five value bytes and let ordinary memory emission recreate the padding.
// The long-double check guards against the previous float/double-only path
// crashing or silently leaving x87 constants native-endian.
struct __attribute__((scalar_storage_order("big-endian"))) ExtendedConstant {
  _BitInt(40) bitint_value;
  long double long_double_value;
};
struct ExtendedConstant extended_constant = {0x0102030405, 1.0L};
// CHECK: @extended_constant ={{.*}} global %struct.ExtendedConstant { i64 21542142465, x86_fp80 {{.*}} }
