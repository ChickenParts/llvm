// REQUIRES: vax-registered-target
// RUN: %clang_cc1 -triple vax-unknown-none-elf -emit-llvm -o - %s | FileCheck %s

// The GNU VAX ABI gives 64-bit scalars longword alignment while retaining
// their full 64-bit size.
// CHECK: target datalayout = "e-m:e-p:32:32-i64:32-f64:32-a:0:32-n32-S32"
// CHECK-DAG: @ll_global = global i64 0, align 4
// CHECK-DAG: @double_global = global double {{.*}}, align 4
// CHECK-DAG: @long_double_global = global double {{.*}}, align 4
unsigned long long ll_global;
double double_global;
long double long_double_global;

struct LLMember { char tag; unsigned long long value; };
struct DMember { char tag; double value; };
struct LDMember { char tag; long double value; };

int align_long_long(void) { return _Alignof(unsigned long long); }
int align_double(void) { return _Alignof(double); }
int align_long_double(void) { return _Alignof(long double); }
int size_long_long(void) { return sizeof(unsigned long long); }
int size_double(void) { return sizeof(double); }
int size_long_double(void) { return sizeof(long double); }
int offset_long_long(void) { return __builtin_offsetof(struct LLMember, value); }
int offset_double(void) { return __builtin_offsetof(struct DMember, value); }
int offset_long_double(void) { return __builtin_offsetof(struct LDMember, value); }

// CHECK-LABEL: define{{.*}} i32 @align_long_long()
// CHECK: ret i32 4
// CHECK-LABEL: define{{.*}} i32 @align_double()
// CHECK: ret i32 4
// CHECK-LABEL: define{{.*}} i32 @align_long_double()
// CHECK: ret i32 4
// CHECK-LABEL: define{{.*}} i32 @size_long_long()
// CHECK: ret i32 8
// CHECK-LABEL: define{{.*}} i32 @size_double()
// CHECK: ret i32 8
// CHECK-LABEL: define{{.*}} i32 @size_long_double()
// CHECK: ret i32 8
// CHECK-LABEL: define{{.*}} i32 @offset_long_long()
// CHECK: ret i32 4
// CHECK-LABEL: define{{.*}} i32 @offset_double()
// CHECK: ret i32 4
// CHECK-LABEL: define{{.*}} i32 @offset_long_double()
// CHECK: ret i32 4

unsigned long long local_i64(unsigned long long value) {
  volatile unsigned long long local = value;
  return local;
}

// CHECK-LABEL: define{{.*}} @local_i64(
// CHECK: %value.addr = alloca i64, align 4
// CHECK: %local = alloca i64, align 4
// CHECK: store i64 %value, ptr %value.addr, align 4
// CHECK: store volatile i64 {{.*}}, ptr %local, align 4
// CHECK: load volatile i64, ptr %local, align 4
