// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mrelocation-model static -mmemory-model=small -O1 -fno-optimize-sibling-calls -S -o - %s | FileCheck %s --check-prefixes=COMMON,DEFAULT-NEAR
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mrelocation-model static -mmemory-model=medium -O1 -fno-optimize-sibling-calls -S -o - %s | FileCheck %s --check-prefixes=COMMON,DEFAULT-FAR
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mrelocation-model static -mmemory-model=compact -O1 -fno-optimize-sibling-calls -S -o - %s | FileCheck %s --check-prefixes=COMMON,DEFAULT-NEAR
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mrelocation-model static -mmemory-model=large -O1 -fno-optimize-sibling-calls -S -o - %s | FileCheck %s --check-prefixes=COMMON,DEFAULT-FAR

// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mrelocation-model static -mmemory-model=compact -O1 -emit-obj -o %t.compact.o %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mrelocation-model static -mmemory-model=large -O1 -emit-obj -o %t.large.o %s

// The DOS driver selects static relocation; cc1 otherwise defaults to PIC.
// Addition may read its arguments in either order. Require every ABI stack
// offset while leaving instruction scheduling free to choose their order.
int default_add(int a, int b) __attribute__((noinline)) { return a + b; }
// DEFAULT-NEAR-LABEL: default_add:
// DEFAULT-NEAR-DAG: 4(%bp)
// DEFAULT-NEAR-DAG: 6(%bp)
// DEFAULT-NEAR: {{^[ \t]*retw}}
// DEFAULT-FAR-LABEL: default_add:
// DEFAULT-FAR-DAG: 6(%bp)
// DEFAULT-FAR-DAG: 8(%bp)
// DEFAULT-FAR: lretw

int explicit_near_add(int a, int b)
    __attribute__((address_space(5), noinline)) { return a + b; }
// COMMON-LABEL: explicit_near_add:
// COMMON-DAG: 4(%bp)
// COMMON-DAG: 6(%bp)
// COMMON: {{^[ \t]*retw}}

int explicit_far_add(int a, int b)
    __attribute__((address_space(6), noinline)) { return a + b; }
// COMMON-LABEL: explicit_far_add:
// COMMON-DAG: 6(%bp)
// COMMON-DAG: 8(%bp)
// COMMON: lretw

int explicit_far_pascal(int a, int b, int c)
    __attribute__((address_space(6), pascal, noinline)) { return a + b + c; }
// COMMON-LABEL: explicit_far_pascal:
// COMMON-DAG: 10(%bp)
// COMMON-DAG: 8(%bp)
// COMMON-DAG: 6(%bp)
// COMMON: lretw $6

int explicit_far_stdcall(int a, int b)
    __attribute__((address_space(6), stdcall, noinline)) { return a - b; }
// COMMON-LABEL: explicit_far_stdcall:
// COMMON: 6(%bp)
// COMMON: 8(%bp)
// COMMON: lretw $4

int explicit_far_watcall(int a, int b, int c, int d, int e)
    __attribute__((address_space(6), watcall, noinline)) {
  return a + b + c + d + e;
}
// COMMON-LABEL: explicit_far_watcall:
// COMMON: 6(%bp)
// COMMON: lretw $2

extern int default_external(int, int);
extern int near_external(int, int) __attribute__((address_space(5)));
extern int far_external(int, int) __attribute__((address_space(6)));
typedef int (__far *far_function_pointer)(int);
typedef int (__near *near_function_pointer)(int);

int call_default_external(int a, int b) { return default_external(a, b); }
// DEFAULT-NEAR-LABEL: call_default_external:
// DEFAULT-NEAR: {{^[ \t]*callw[ \t]+}}default_external
// DEFAULT-FAR-LABEL: call_default_external:
// DEFAULT-FAR: lcall{{.*}}default_external

int call_near_external(int a, int b) { return near_external(a, b); }
// COMMON-LABEL: call_near_external:
// COMMON: {{^[ \t]*callw[ \t]+}}near_external

int call_far_external(int a, int b) { return far_external(a, b); }
// COMMON-LABEL: call_far_external:
// COMMON: lcall{{.*}}far_external

int call_far_indirect(far_function_pointer function, int value) {
  return function(value);
}
// COMMON-LABEL: call_far_indirect:
// COMMON: movw
// COMMON: movw
// COMMON: lcall{{w?}} {{.*}}(%bp)

int call_near_indirect(near_function_pointer function, int value) {
  return function(value);
}
// COMMON-LABEL: call_near_indirect:
// COMMON: {{^[ \t]*callw}}
