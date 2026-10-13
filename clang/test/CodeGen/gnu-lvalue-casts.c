// RUN: %clang_cc1 -std=gnu89 -fgnu-lvalue-casts -O0 -emit-llvm -o - %s | FileCheck %s

signed char narrow_value;
volatile unsigned char volatile_value;
int *integer_pointer;
unsigned char side_effect_array[4];
int side_effect_count;

static int next_index(void) {
  ++side_effect_count;
  return 0;
}

int write_back_narrow_value(void) {
  return ((unsigned int)(signed char)narrow_value = 0x10001u);
}

int update_narrow_value(void) {
  return (int)narrow_value += 300;
}

int update_volatile_value(void) {
  return ++(int)volatile_value;
}

unsigned char *advance_as_bytes(int amount) {
  return (unsigned char *)integer_pointer += amount;
}

int update_side_effect_element(int amount) {
  return (int)side_effect_array[next_index()] += amount;
}

// CHECK-LABEL: define{{.*}} i32 @write_back_narrow_value()
// CHECK: store i8
// CHECK: ret i32
// CHECK-LABEL: define{{.*}} i32 @update_narrow_value()
// CHECK: load i8
// CHECK: store i8
// CHECK: ret i32
// CHECK-LABEL: define{{.*}} i32 @update_volatile_value()
// CHECK: load volatile i8
// CHECK-NOT: load volatile i8
// CHECK: store volatile i8
// CHECK-NOT: store volatile i8
// CHECK-LABEL: define{{.*}} ptr @advance_as_bytes(i32
// CHECK: getelementptr{{.*}} i8
// CHECK: store ptr
// CHECK-LABEL: define{{.*}} i32 @update_side_effect_element(i32
// CHECK: call i32 @next_index()
// CHECK-NOT: call i32 @next_index()
// CHECK: load i8
// CHECK: store i8
