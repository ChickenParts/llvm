// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=small -O0 -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=small -Oz -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=small -Oz -flto -emit-llvm-bc -o %t.bc %s
// RUN: llvm-dis %t.bc -o - | FileCheck %s

typedef unsigned long __attribute__((address_space(2))) *ss_u32;
typedef unsigned long long __attribute__((address_space(3))) *far_u64;
typedef unsigned long __attribute__((address_space(4))) *huge_u32;

// CHECK-LABEL: define{{.*}} @cp_ss(
// CHECK: load i32, ptr addrspace(2) {{.*}}!ia16.nonwrapping-object ![[FOUR:[0-9]+]]
// CHECK: store i32 {{.*}}, ptr addrspace(2) {{.*}}!ia16.nonwrapping-object ![[FOUR]]
void cp_ss(ss_u32 d, ss_u32 s) { d[0] = s[0]; d[1] = s[1] + d[2]; }

// CHECK-LABEL: define{{.*}} @cp_far(
// CHECK: load i64, ptr addrspace(3) {{.*}}!ia16.nonwrapping-object ![[EIGHT:[0-9]+]]
// CHECK: store i64 {{.*}}, ptr addrspace(3) {{.*}}!ia16.nonwrapping-object ![[EIGHT]]
void cp_far(far_u64 d, far_u64 s) { *d = *s; }

// CHECK-LABEL: define{{.*}} @cp_huge(
// CHECK: load i32, ptr addrspace(4) {{[^!]*}}{{(!tbaa ![0-9]+)?}}{{$}}
// CHECK: store i32 {{.*}}, ptr addrspace(4) {{[^!]*}}{{(!tbaa ![0-9]+)?}}{{$}}
void cp_huge(huge_u32 d, huge_u32 s) { *d = *s; }

// CHECK-LABEL: define{{.*}} @cp_volatile(
// CHECK: load volatile i32, ptr addrspace(2) {{[^!]*}}{{(!tbaa ![0-9]+)?}}{{$}}
// CHECK: store volatile i32 {{.*}}, ptr addrspace(2) {{[^!]*}}{{(!tbaa ![0-9]+)?}}{{$}}
void cp_volatile(volatile unsigned long __attribute__((address_space(2))) *d,
                 volatile unsigned long __attribute__((address_space(2))) *s) {
  *d = *s;
}

// CHECK-DAG: ![[FOUR]] = !{i32 4}
// CHECK-DAG: ![[EIGHT]] = !{i32 8}
