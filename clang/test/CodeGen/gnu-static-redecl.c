// RUN: %clang_cc1 -std=gnu89 -fgnu-static-redecl -Wno-implicit-function-declaration -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang_cc1 -std=gnu89 -fgnu-static-redecl -Wno-implicit-function-declaration -emit-obj -o %t.o %s
// RUN: %llvm-nm --defined-only %t.o | FileCheck %s --check-prefix=NM

int explicit_target(void);
int (*address_before_definition)(void) = explicit_target;
int call_before_definition(void) { return explicit_target(); }
static int explicit_target(void) { return 7; }

int call_implicit_target(void) { return implicit_target(); }
static int implicit_target(void) { return 9; }

// IR: @address_before_definition = {{.*}}global ptr @explicit_target
// The global initializer causes the static definition to be emitted first.
// IR-LABEL: define internal i32 @explicit_target()
// IR-LABEL: define dso_local i32 @call_before_definition()
// IR: call i32 @explicit_target()
// IR-LABEL: define dso_local i32 @call_implicit_target()
// IR: call i32 @implicit_target()
// IR-LABEL: define internal i32 @implicit_target()
// NM-DAG: {{[0-9a-f]+}} t explicit_target
// NM-DAG: {{[0-9a-f]+}} t implicit_target
