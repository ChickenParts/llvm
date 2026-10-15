// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=gnu11 -fgnu-incomplete-extern-arrays -emit-llvm -o - %s | FileCheck %s --implicit-check-not=unused_items --implicit-check-not=getelementptr --implicit-check-not="@address_items = global"

struct NeverComplete;
extern struct NeverComplete unused_items[];
extern struct NeverComplete address_items[];

void *get_array_address(void) { return &address_items; }
void *decay_array(void) { return address_items; }

// The incomplete element has no layout, so CodeGen uses an opaque byte-array
// placeholder for this external declaration. It must not become a definition
// or an element-address calculation; both operations only preserve the symbol
// address until a complete declaration is available.
// CHECK: @address_items = external global [0 x i8]
// CHECK-LABEL: define{{.*}} ptr @get_array_address()
// CHECK: ret ptr @address_items
// CHECK-LABEL: define{{.*}} ptr @decay_array()
// CHECK: ret ptr @address_items
