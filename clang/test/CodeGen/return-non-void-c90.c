/*
REQUIRES: native
RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c90 -O0 -emit-llvm -o - %s | FileCheck %s
RUN: %clang -std=c90 -O0 %s -o %t && %t
RUN: %clang -std=c90 -O2 %s -o %t && %t
*/

int scalar_return(void) { return; }
void *pointer_return(void) { return; }

struct Large {
  long values[4];
};

struct Large aggregate_return(void) { return; }

static int side_effect_count;
void side_effect(void) { ++side_effect_count; }
int side_effect_then_return(void) {
  side_effect();
  return;
}

void caller_discards_result(void) {
  side_effect_then_return();
}

int main(void) {
  caller_discards_result();
  if (side_effect_count != 1)
    return 1;
  caller_discards_result();
  return side_effect_count != 2;
}

// CHECK-LABEL: define{{.*}} i32 @scalar_return()
// CHECK-NOT: store i32
// CHECK: ret i32

// CHECK-LABEL: define{{.*}} ptr @pointer_return()
// CHECK-NOT: store ptr
// CHECK: ret ptr

// CHECK-LABEL: define{{.*}} void @aggregate_return(
// CHECK-NOT: store
// CHECK: ret void

// CHECK-LABEL: define{{.*}} i32 @side_effect_then_return()
// CHECK: call void @side_effect()
// CHECK-NOT: store i32
// CHECK: ret i32

// CHECK-LABEL: define{{.*}} void @caller_discards_result()
// CHECK: call i32 @side_effect_then_return()
// CHECK: ret void
