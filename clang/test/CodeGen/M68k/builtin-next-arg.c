// RUN: %clang_cc1 -triple m68k-next-nextstep -emit-llvm -o - %s | FileCheck %s

typedef char *va_list;
#define __va_rounded_size(TYPE)                                               \
  (((sizeof(TYPE) + sizeof(int) - 1) / sizeof(int)) * sizeof(int))
#define va_start(AP, LASTARG) (AP = ((char *)__builtin_next_arg()))
#define va_end(AP)
#define va_arg(AP, TYPE)                                                      \
  (AP += __va_rounded_size(TYPE),                                             \
   *((TYPE *)(AP - __va_rounded_size(TYPE))))

int read_int(int fixed, ...) {
  va_list ap;
  va_start(ap, fixed);
  int value = va_arg(ap, int);
  va_end(ap);
  return value;
}

int read_mixed(int tag, double anchor, const char *fixed, ...) {
  va_list ap;
  va_start(ap, fixed);
  int small = va_arg(ap, int);
  const char *pointer = va_arg(ap, const char *);
  double real = va_arg(ap, double);
  return tag + (int)anchor + small + pointer[0] + (int)real;
}

int read_after_small(unsigned char lead, short fixed, ...) {
  va_list ap;
  va_start(ap, fixed);
  int value = va_arg(ap, int);
  return lead + fixed + value;
}

// The NeXTSTEP header's zero-argument builtin initializes the cursor at the
// first unnamed argument using the same ABI lowering as llvm.va_start.
// CHECK-LABEL: define{{.*}} i32 @read_int(
// CHECK: call void @llvm.va_start.p0(ptr
// CHECK: load ptr, ptr
// CHECK-LABEL: define{{.*}} i32 @read_mixed(
// CHECK: call void @llvm.va_start.p0(ptr
// CHECK: load ptr, ptr
// CHECK-LABEL: define{{.*}} i32 @read_after_small(
// CHECK: call void @llvm.va_start.p0(ptr
// CHECK: load ptr, ptr
