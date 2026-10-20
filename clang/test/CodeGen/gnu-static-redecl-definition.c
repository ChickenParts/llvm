// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=gnu89 -fgnu-static-redecl -emit-llvm -o - %s | FileCheck %s --check-prefix=ENABLED
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=gnu89 -emit-llvm -o - %s | FileCheck %s --check-prefix=DEFAULT
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=gnu89 -fgnu-static-redecl -emit-obj -o %t.o %s
// RUN: llvm-nm --defined-only %t.o | FileCheck %s --check-prefix=NM
// RUN: llvm-nm --undefined-only %t.o | FileCheck %s --check-prefix=NM-UNDEF

static int target(void);
int target(void);
int (*address_before_definition)(void) = target;
int caller_before_definition(void) { return target(); }
int target(void) { return 7; }

int ordinary_external(void) { return 12; }

static int explicit_static(void);
int (*explicit_static_address)(void) = explicit_static;
static int explicit_static(void) { return 8; }

static int explicit_extern(void);
int (*explicit_extern_address)(void) = explicit_extern;
extern int explicit_extern(void) { return 9; }

static int object = 10;
int get_object(void) { return object; }

static int caller_only_target(void);
int caller_only(void) { return caller_only_target(); }

// With the option, the unqualified definition changes the whole declaration
// chain's linkage, including the earlier address constant and call.
// ENABLED: @address_before_definition = {{.*}}global ptr @target
// ENABLED: @explicit_static_address = {{.*}}global ptr @explicit_static
// ENABLED: @explicit_extern_address = {{.*}}global ptr @explicit_extern
// ENABLED: @object = internal global i32 10
// ENABLED-LABEL: define dso_local i32 @target()
// ENABLED-LABEL: define dso_local i32 @caller_before_definition()
// ENABLED: call i32 @target()
// ENABLED-LABEL: define internal i32 @explicit_static()
// ENABLED-LABEL: define internal i32 @explicit_extern()
// ENABLED-LABEL: define dso_local i32 @caller_only()
// ENABLED: call i32 @caller_only_target()
// ENABLED: declare i32 @caller_only_target()

// Without the option, the definition inherits the earlier static linkage.
// DEFAULT: @address_before_definition = {{.*}}global ptr @target
// DEFAULT: @explicit_static_address = {{.*}}global ptr @explicit_static
// DEFAULT: @explicit_extern_address = {{.*}}global ptr @explicit_extern
// DEFAULT: @object = internal global i32 10
// DEFAULT-LABEL: define internal i32 @target()
// DEFAULT-LABEL: define dso_local i32 @caller_before_definition()
// DEFAULT: call i32 @target()
// DEFAULT-LABEL: define internal i32 @explicit_static()
// DEFAULT-LABEL: define internal i32 @explicit_extern()

// NM-DAG: {{[0-9a-f]+}} T target
// NM-DAG: {{[0-9a-f]+}} T ordinary_external
// NM-DAG: {{[0-9a-f]+}} t explicit_static
// NM-DAG: {{[0-9a-f]+}} t explicit_extern
// NM-DAG: {{[0-9a-f]+}} d object
// NM-UNDEF: U caller_only_target
