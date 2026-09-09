// RUN: %clang_cc1 -triple m68k-apple-classic -target-cpu M68000 \
// RUN:   -std=c11 -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple m68k-apple-classic -target-cpu M68000 \
// RUN:   -x c++ -std=c++23 -fsyntax-only -verify %s
// expected-no-diagnostics

#if defined(__cplusplus)
#define STATIC_ASSERT(...) static_assert(__VA_ARGS__)
#define ALIGNOF(type) alignof(type)
#else
#define STATIC_ASSERT(...) _Static_assert(__VA_ARGS__)
#define ALIGNOF(type) _Alignof(type)
#endif

#define OFFSETOF(type, member) __builtin_offsetof(type, member)

struct ByteInt {
  char byte;
  int value;
};

struct ByteLongLong {
  char byte;
  long long value;
};

struct ByteFloat {
  char byte;
  float value;
};

struct ByteDouble {
  char byte;
  double value;
};

struct BytePointer {
  char byte;
  void *value;
};

struct Mixed {
  char byte;
  long long wide_integer;
  double wide_float;
  float narrow_float;
  int integer;
  void *pointer;
};

STATIC_ASSERT(sizeof(short) == 2, "short width changed");
STATIC_ASSERT(sizeof(int) == 4, "int width changed");
STATIC_ASSERT(sizeof(long) == 4, "long width changed");
STATIC_ASSERT(sizeof(long long) == 8, "long long width changed");
STATIC_ASSERT(sizeof(float) == 4, "float width changed");
STATIC_ASSERT(sizeof(double) == 8, "double width changed");
STATIC_ASSERT(sizeof(long double) == 8, "long double width changed");
STATIC_ASSERT(sizeof(void *) == 4, "pointer width changed");

STATIC_ASSERT(ALIGNOF(char) == 1, "byte alignment changed");
STATIC_ASSERT(ALIGNOF(short) == 2, "word alignment changed");
STATIC_ASSERT(ALIGNOF(int) == 2, "int alignment changed");
STATIC_ASSERT(ALIGNOF(long) == 2, "long alignment changed");
STATIC_ASSERT(ALIGNOF(long long) == 2, "long long alignment changed");
STATIC_ASSERT(ALIGNOF(float) == 2, "float alignment changed");
STATIC_ASSERT(ALIGNOF(double) == 2, "double alignment changed");
STATIC_ASSERT(ALIGNOF(long double) == 2, "long double alignment changed");
STATIC_ASSERT(ALIGNOF(void *) == 2, "pointer alignment changed");

STATIC_ASSERT(OFFSETOF(struct ByteInt, value) == 2,
              "int field is not word aligned");
STATIC_ASSERT(sizeof(struct ByteInt) == 6, "ByteInt layout changed");
STATIC_ASSERT(OFFSETOF(struct ByteLongLong, value) == 2,
              "long long field is not word aligned");
STATIC_ASSERT(sizeof(struct ByteLongLong) == 10,
              "ByteLongLong layout changed");
STATIC_ASSERT(OFFSETOF(struct ByteFloat, value) == 2,
              "float field is not word aligned");
STATIC_ASSERT(sizeof(struct ByteFloat) == 6, "ByteFloat layout changed");
STATIC_ASSERT(OFFSETOF(struct ByteDouble, value) == 2,
              "double field is not word aligned");
STATIC_ASSERT(sizeof(struct ByteDouble) == 10,
              "ByteDouble layout changed");
STATIC_ASSERT(OFFSETOF(struct BytePointer, value) == 2,
              "pointer field is not word aligned");
STATIC_ASSERT(sizeof(struct BytePointer) == 6,
              "BytePointer layout changed");

STATIC_ASSERT(OFFSETOF(struct Mixed, wide_integer) == 2,
              "mixed long long offset changed");
STATIC_ASSERT(OFFSETOF(struct Mixed, wide_float) == 10,
              "mixed double offset changed");
STATIC_ASSERT(OFFSETOF(struct Mixed, narrow_float) == 18,
              "mixed float offset changed");
STATIC_ASSERT(OFFSETOF(struct Mixed, integer) == 22,
              "mixed int offset changed");
STATIC_ASSERT(OFFSETOF(struct Mixed, pointer) == 26,
              "mixed pointer offset changed");
STATIC_ASSERT(sizeof(struct Mixed) == 30, "mixed record size changed");
STATIC_ASSERT(ALIGNOF(struct Mixed) == 2, "mixed record alignment changed");

struct Mixed mixed;

// CHECK: target datalayout = "E-m:e-p:32:16:32-i8:8:8-i16:16:16-i32:16:32-i64:16:32-i128:16:32-f32:16:32-f64:16:32-a:0:16-n8:16:32-S16"
// CHECK: %struct.Mixed = type { i8, i64, double, float, i32, ptr }
// CHECK: @mixed = global %struct.Mixed zeroinitializer, align 2
