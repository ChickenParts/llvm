#ifndef IA16_MATRIX_MMX_DOGFOOD_H
#define IA16_MATRIX_MMX_DOGFOOD_H

#include <mmintrin.h>

typedef unsigned long long ia16_matrix_mmx_u64;

typedef union {
  __m64 vector;
  ia16_matrix_mmx_u64 bits;
} ia16_matrix_mmx_value;

volatile ia16_matrix_mmx_u64 ia16_matrix_mmx_call_sink;

/*
 * Force the public __m64 type through a real C function boundary.  The IA-16
 * ABI scalarizes <1 x i64>, passes its four little-endian words in two-aligned
 * stack slots, and returns them in AX:DX:CX:BX order.  MMX registers are an
 * implementation detail, not C ABI argument or return registers.
 */
__attribute__((noinline, target("mmx"))) __m64
ia16_matrix_mmx_add_by_value(__m64 left, __m64 right) {
  return _mm_add_pi16(left, right);
}

__attribute__((noinline, target("mmx"))) void
ia16_matrix_mmx_call_abi(void) {
  ia16_matrix_mmx_value left;
  ia16_matrix_mmx_value right;
  ia16_matrix_mmx_value result;

  left.bits = 0x0004000300020001ULL;
  right.bits = 0x0008000700060005ULL;
  result.vector = ia16_matrix_mmx_add_by_value(left.vector, right.vector);
  _mm_empty();
  ia16_matrix_mmx_call_sink = result.bits;
}

#endif /* IA16_MATRIX_MMX_DOGFOOD_H */
