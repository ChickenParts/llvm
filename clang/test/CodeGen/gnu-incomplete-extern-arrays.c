// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=gnu11 -fgnu-incomplete-extern-arrays -emit-llvm -o - %s | FileCheck %s --implicit-check-not=unused_items

struct Incomplete;
extern struct Incomplete unused_items[];
extern struct Incomplete address_items[];

void *get_array_address(void) { return &address_items; }
void *decay_array(void) { return address_items; }

struct CompleteLater;
extern struct CompleteLater completed_later[];
void *get_completed_later_address(void) { return &completed_later; }
void *decay_completed_later(void) { return completed_later; }

struct CompleteLater {
  int value;
};
struct CompleteLater completed_later[2];

struct Incomplete {
  int value;
};

int read_completed_item(unsigned index) { return address_items[index].value; }

// CHECK-NOT: @unused_items
// CHECK-DAG: %struct.Incomplete = type { i32 }
// CHECK-DAG: %struct.CompleteLater = type { i32 }
// CHECK: @address_items = external global [0 x i8], align 1
// CHECK: @completed_later = {{.*}}global [2 x %struct.CompleteLater]
// CHECK: define{{.*}} ptr @get_array_address()
// CHECK: ret ptr @address_items
// CHECK: define{{.*}} ptr @decay_array()
// CHECK: ret ptr @address_items
// CHECK: define{{.*}} ptr @get_completed_later_address()
// CHECK: ret ptr @completed_later
// CHECK: define{{.*}} ptr @decay_completed_later()
// CHECK: ret ptr @completed_later
// CHECK-LABEL: define{{.*}} i32 @read_completed_item(
// The external declaration uses an address-only [0 x i8] placeholder, while
// the completed element access must use the record's real stride and layout.
// CHECK: getelementptr inbounds{{( nuw)?}} [0 x %struct.Incomplete], ptr @address_items, i64 0, i64
// CHECK: getelementptr inbounds{{( nuw)?}} %struct.Incomplete, ptr {{.*}}, i32 0, i32 0
// CHECK: load i32, ptr
