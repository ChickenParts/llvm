// RUN: %clang_cc1 -std=gnu89 -fgnu-static-redecl -fnext-pointer-target-qualifier-compat -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -std=gnu89 -O1 -fgnu-static-redecl -fnext-pointer-target-qualifier-compat -emit-llvm -o - %s | FileCheck %s

extern const char *cache[3];
const char **address_before_definition = cache;
const char *read_before_definition(void) { return cache[0]; }
static char *cache[3] = {0};
extern char *cache[3];
char **address_after_definition = cache;
char **block_extern_after_definition(void) {
  extern char *cache[3];
  return cache;
}

extern int initialized[2];
static int initialized[2] = {1, 2};
int *get_initialized(void) { return initialized; }

extern int tentative[2];
static int tentative[2];
int *get_tentative(void) { return tentative; }

// CHECK-DAG: @cache = internal global [3 x ptr] zeroinitializer
// CHECK-DAG: @address_before_definition = {{.*}}global ptr @cache
// CHECK-DAG: @address_after_definition = {{.*}}global ptr @cache
// CHECK-DAG: @initialized = internal global [2 x i32] [i32 1, i32 2]
// CHECK-DAG: @tentative = internal global [2 x i32] zeroinitializer
