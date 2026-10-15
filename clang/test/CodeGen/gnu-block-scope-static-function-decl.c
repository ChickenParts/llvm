// RUN: %clang_cc1 -std=gnu89 -fgnu-block-scope-static-function-decl -emit-llvm -o - %s | FileCheck %s

static void prior_static(void);
void calls_prior_static(int cond) {
  if (cond) {
    static void prior_static(void);
    prior_static();
  }
}
static void prior_static(void) {}

void calls_later_static_definition(void) {
  {
    static void later_static(void);
    later_static();
  }
}
static void later_static(void) {}

// CHECK-LABEL: define dso_local void @calls_prior_static(
// CHECK: call void @prior_static()
// CHECK-LABEL: define internal void @prior_static()
// CHECK-LABEL: define dso_local void @calls_later_static_definition()
// CHECK: call void @later_static()
// CHECK-LABEL: define internal void @later_static()
