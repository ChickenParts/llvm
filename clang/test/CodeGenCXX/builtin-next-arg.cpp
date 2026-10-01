// RUN: %clang_cc1 -triple m68k-next-nextstep -emit-llvm -o - %s | FileCheck %s

using va_list = char *;
#define va_start(AP, LASTARG) (AP = ((char *)__builtin_next_arg()))

int read_int(int fixed, ...) {
  va_list ap;
  va_start(ap, fixed);
  return *reinterpret_cast<int *>(ap);
}

// CHECK-LABEL: define{{.*}} i32 @_Z8read_intiz(
// CHECK: call void @llvm.va_start.p0(ptr
// CHECK: load ptr, ptr
