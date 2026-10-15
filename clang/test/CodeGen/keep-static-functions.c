// RUN: %clang_cc1 -O0 -fkeep-static-functions -emit-llvm %s -o - -triple x86_64-unknown-linux-gnu | FileCheck %s --check-prefix=KEEP --implicit-check-not=@prototype_only --implicit-check-not=@unused_static_variable
// RUN: %clang_cc1 -O1 -fkeep-static-functions -emit-llvm %s -o - -triple x86_64-unknown-linux-gnu | FileCheck %s --check-prefix=KEEP --implicit-check-not=@prototype_only --implicit-check-not=@unused_static_variable
// RUN: %clang_cc1 -O2 -fkeep-static-functions -emit-llvm %s -o - -triple x86_64-unknown-linux-gnu | FileCheck %s --check-prefix=KEEP --implicit-check-not=@prototype_only --implicit-check-not=@unused_static_variable
// RUN: %clang_cc1 -Oz -fkeep-static-functions -emit-llvm %s -o - -triple x86_64-unknown-linux-gnu | FileCheck %s --check-prefix=KEEP --implicit-check-not=@prototype_only --implicit-check-not=@unused_static_variable
// RUN: %clang_cc1 -O1 -fkeep-static-functions -emit-llvm %s -o - -triple x86_64-unknown-linux-gnu | FileCheck %s --check-prefix=OPT
// RUN: %clang_cc1 -O1 -emit-llvm %s -o - -triple x86_64-unknown-linux-gnu | FileCheck %s --check-prefix=DEFAULT
// RUN: %clang_cc1 -O1 -fno-keep-static-functions -emit-llvm %s -o - -triple x86_64-unknown-linux-gnu | FileCheck %s --check-prefix=DEFAULT

static int plain_static(int x) { return x * 0 + 7; }
static inline int static_inline(int x) { return x + 1; }
static int inherited_static(int);
int inherited_static(int x) { return x + 2; }
static int prototype_only(int);
static int asm_only_helper(void) { __asm__("nop"); return 0; }
static void asm_label_carrier(void) {
  __asm__(".globl _retained_asm_label");
  __asm__("_retained_asm_label:");
  __asm__("jsr _asm_only_helper");
  __asm__("rte");
}
static int unused_static_variable = 17;
int externally_visible(int x) { return x + 3; }

// KEEP: @llvm{{(\.compiler)?}}.used = appending global [5 x ptr] [
// KEEP-DAG: ptr @plain_static
// KEEP-DAG: ptr @static_inline
// KEEP-DAG: ptr @inherited_static
// KEEP-DAG: ptr @asm_only_helper
// KEEP-DAG: ptr @asm_label_carrier
// KEEP-DAG: define internal {{.*}}@plain_static(
// KEEP-DAG: define internal {{.*}}@static_inline(
// KEEP-DAG: define internal {{.*}}@inherited_static(
// KEEP-DAG: define internal {{.*}}@asm_only_helper(
// KEEP-DAG: define internal {{.*}}@asm_label_carrier(
// KEEP-NOT: @prototype_only
// KEEP-NOT: @unused_static_variable
// KEEP: define {{.*}}@externally_visible(
// OPT-LABEL: define internal {{.*}}@plain_static(
// OPT: ret i32 7
// DEFAULT-NOT: @llvm{{(\.compiler)?}}.used
// DEFAULT-NOT: @plain_static
// DEFAULT-NOT: @static_inline
// DEFAULT-NOT: @inherited_static
// DEFAULT-NOT: @prototype_only
// DEFAULT-NOT: @asm_only_helper
// DEFAULT-NOT: @asm_label_carrier
// DEFAULT-NOT: @unused_static_variable
// DEFAULT: define {{.*}}@externally_visible(
