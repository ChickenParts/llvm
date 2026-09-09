// RUN: %clang_cc1 -std=gnu11 -triple x86_64-unknown-linux-gnu -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -std=gnu11 -triple i386-unknown-linux-gnu -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -std=gnu11 -triple x86_64-unknown-linux-gnu -O2 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -std=gnu11 -triple i386-unknown-linux-gnu -O2 -emit-llvm -o /dev/null %s

// x86 long double has fewer semantic bits than object bits. Reverse-order
// constant emission represents each complete object as i128 on x86-64 and i96
// on i386 so its padding participates in the byte reversal. Arrays, complex
// pairs and atomic wrappers must therefore be rebuilt with layout-equivalent
// aggregate LLVM types rather than retaining x86_fp80 element types.

struct __attribute__((scalar_storage_order("big-endian"))) PaddedAggregate {
  long double values[2];
  long double matrix[2][2];
  long double _Complex complex_value;
  _Atomic(long double) atomic_value;
  _Atomic(long double _Complex) atomic_complex;
};

struct PaddedAggregate padded_global = {
    .values = {0x1.2p3L, -0x1.4p5L},
    .matrix = {{0x1.1p1L, 0x1.2p2L}, {0x1.3p3L, 0x1.4p4L}},
    .complex_value = 0x1.5p5L + 0x1.6p6Li,
    .atomic_value = 0x1.7p7L,
    .atomic_complex = 0x1.8p8L + 0x1.9p9Li,
};

struct NativePaddedAggregate {
  long double values[2];
  long double _Complex complex_value;
};

typedef struct NativePaddedAggregate
    __attribute__((scalar_storage_order("big-endian"))) PaddedView;

PaddedView padded_typedef_view = {
    .values = {0x1.ap1L, -0x1.bp2L},
    .complex_value = 0x1.cp3L + 0x1.dp4Li,
};

void emit_static_local(void) {
  static struct PaddedAggregate local = {
      .values = {0x1.ep1L, 0x1.fp2L},
      .matrix = {{0x1.1p3L, 0x1.2p4L}, {0x1.3p5L, 0x1.4p6L}},
      .complex_value = 0x1.5p7L + 0x1.6p8Li,
      .atomic_value = 0x1.7p9L,
      .atomic_complex = 0x1.8p10L + 0x1.9p11Li,
  };
  (void)local;
}

// Zero components must use the same converted storage type as nonzero ones.
struct __attribute__((scalar_storage_order("big-endian"))) MixedComplex {
  long double _Complex values[3];
};
struct MixedComplex mixed_complex = {{1.0L, 1.0Li, 0.0L}};
