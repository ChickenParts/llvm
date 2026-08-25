/*===---- __mmintrin_ia16.h - Native Pentium MMX intrinsics for IA-16 -----===
 *
 * Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * See https://llvm.org/LICENSE.txt for license information.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 *
 *===----------------------------------------------------------------------===
 *
 * The historical i386 MMX header models 32-bit lanes with C `int`.  IA-16 has
 * a 16-bit int, so this header uses `long` for the architectural i32 lanes and
 * emits the original MMX instructions through the GCC-compatible `y` register
 * constraint.  SSE/MMX2 operations intentionally remain outside this header.
 *
 * As on original hardware, callers must execute _mm_empty() before returning
 * to x87 floating-point code.
 *
 *===----------------------------------------------------------------------===
 */

#ifndef __MMINTRIN_H
#define __MMINTRIN_H

#if !defined(__ia16__)
#error "This internal header is only meant to be used on the IA-16 target"
#endif

#if !defined(__MMX__)
#error "MMX intrinsics require -mcpu=pentium-mmx or -mmmx"
#endif

typedef long long __m64 __attribute__((__vector_size__(8), __aligned__(8)));
typedef long long __v1di __attribute__((__vector_size__(8)));
typedef unsigned long long __v1du __attribute__((__vector_size__(8)));
typedef long __v2si __attribute__((__vector_size__(8)));
typedef unsigned long __v2su __attribute__((__vector_size__(8)));
typedef short __v4hi __attribute__((__vector_size__(8)));
typedef unsigned short __v4hu __attribute__((__vector_size__(8)));
typedef char __v8qi __attribute__((__vector_size__(8)));
typedef signed char __v8qs __attribute__((__vector_size__(8)));
typedef unsigned char __v8qu __attribute__((__vector_size__(8)));

#define __IA16_MMX_FN                                                         \
  static __inline__ __attribute__((__always_inline__, __nodebug__,            \
                                   __target__("mmx"),                          \
                                   __min_vector_width__(64)))

#define __IA16_MMX_BINARY(__name, __instruction)                              \
  __IA16_MMX_FN __m64 __name(__m64 __a, __m64 __b) {                         \
    __asm__ __volatile__(__instruction " %1, %0"                              \
                         : "+y"(__a)                                           \
                         : "y"(__b));                                          \
    return __a;                                                               \
  }

__IA16_MMX_FN void _mm_empty(void) {
  __asm__ __volatile__("emms" ::: "memory");
}

/* Scalar/vector construction and extraction.  `long` is the IA-16 i32 type. */
__IA16_MMX_FN __m64 _mm_cvtsi32_si64(long __i) {
  return (__m64)(__extension__ __v2si){__i, 0};
}

__IA16_MMX_FN long _mm_cvtsi64_si32(__m64 __m) {
  return ((__v2si)__m)[0];
}

__IA16_MMX_FN __m64 _mm_cvtsi64_m64(long long __i) {
  return (__m64)(__extension__ __v1di){__i};
}

__IA16_MMX_FN long long _mm_cvtm64_si64(__m64 __m) {
  return ((__v1di)__m)[0];
}

__IA16_MMX_FN __m64 _mm_setzero_si64(void) {
  return (__m64)(__extension__ __v1du){0};
}

__IA16_MMX_FN __m64 _mm_set_pi32(long __e1, long __e0) {
  return (__m64)(__extension__ __v2si){__e0, __e1};
}

__IA16_MMX_FN __m64 _mm_setr_pi32(long __e0, long __e1) {
  return (__m64)(__extension__ __v2si){__e0, __e1};
}

__IA16_MMX_FN __m64 _mm_set1_pi32(long __a) {
  return (__m64)(__extension__ __v2si){__a, __a};
}

__IA16_MMX_FN __m64 _mm_set_pi16(short __e3, short __e2, short __e1,
                                  short __e0) {
  return (__m64)(__extension__ __v4hi){__e0, __e1, __e2, __e3};
}

__IA16_MMX_FN __m64 _mm_setr_pi16(short __e0, short __e1, short __e2,
                                   short __e3) {
  return (__m64)(__extension__ __v4hi){__e0, __e1, __e2, __e3};
}

__IA16_MMX_FN __m64 _mm_set1_pi16(short __a) {
  return (__m64)(__extension__ __v4hi){__a, __a, __a, __a};
}

__IA16_MMX_FN __m64 _mm_set_pi8(char __e7, char __e6, char __e5, char __e4,
                                 char __e3, char __e2, char __e1, char __e0) {
  return (__m64)(__extension__ __v8qi){__e0, __e1, __e2, __e3,
                                      __e4, __e5, __e6, __e7};
}

__IA16_MMX_FN __m64 _mm_setr_pi8(char __e0, char __e1, char __e2, char __e3,
                                  char __e4, char __e5, char __e6, char __e7) {
  return (__m64)(__extension__ __v8qi){__e0, __e1, __e2, __e3,
                                      __e4, __e5, __e6, __e7};
}

__IA16_MMX_FN __m64 _mm_set1_pi8(char __a) {
  return (__m64)(__extension__ __v8qi){__a, __a, __a, __a,
                                      __a, __a, __a, __a};
}

/* Pack and unpack. */
__IA16_MMX_BINARY(_mm_packs_pi16, "packsswb")
__IA16_MMX_BINARY(_mm_packs_pi32, "packssdw")
__IA16_MMX_BINARY(_mm_packs_pu16, "packuswb")
__IA16_MMX_BINARY(_mm_unpackhi_pi8, "punpckhbw")
__IA16_MMX_BINARY(_mm_unpackhi_pi16, "punpckhwd")
__IA16_MMX_BINARY(_mm_unpackhi_pi32, "punpckhdq")
__IA16_MMX_BINARY(_mm_unpacklo_pi8, "punpcklbw")
__IA16_MMX_BINARY(_mm_unpacklo_pi16, "punpcklwd")
__IA16_MMX_BINARY(_mm_unpacklo_pi32, "punpckldq")

/* Packed addition and subtraction. */
__IA16_MMX_BINARY(_mm_add_pi8, "paddb")
__IA16_MMX_BINARY(_mm_add_pi16, "paddw")
__IA16_MMX_BINARY(_mm_add_pi32, "paddd")
__IA16_MMX_BINARY(_mm_adds_pi8, "paddsb")
__IA16_MMX_BINARY(_mm_adds_pi16, "paddsw")
__IA16_MMX_BINARY(_mm_adds_pu8, "paddusb")
__IA16_MMX_BINARY(_mm_adds_pu16, "paddusw")
__IA16_MMX_BINARY(_mm_sub_pi8, "psubb")
__IA16_MMX_BINARY(_mm_sub_pi16, "psubw")
__IA16_MMX_BINARY(_mm_sub_pi32, "psubd")
__IA16_MMX_BINARY(_mm_subs_pi8, "psubsb")
__IA16_MMX_BINARY(_mm_subs_pi16, "psubsw")
__IA16_MMX_BINARY(_mm_subs_pu8, "psubusb")
__IA16_MMX_BINARY(_mm_subs_pu16, "psubusw")

/* Multiply and multiply-add. */
__IA16_MMX_BINARY(_mm_madd_pi16, "pmaddwd")
__IA16_MMX_BINARY(_mm_mulhi_pi16, "pmulhw")
__IA16_MMX_BINARY(_mm_mullo_pi16, "pmullw")

/* Logical operations. */
__IA16_MMX_BINARY(_mm_and_si64, "pand")
__IA16_MMX_BINARY(_mm_andnot_si64, "pandn")
__IA16_MMX_BINARY(_mm_or_si64, "por")
__IA16_MMX_BINARY(_mm_xor_si64, "pxor")

/* Comparisons. */
__IA16_MMX_BINARY(_mm_cmpeq_pi8, "pcmpeqb")
__IA16_MMX_BINARY(_mm_cmpeq_pi16, "pcmpeqw")
__IA16_MMX_BINARY(_mm_cmpeq_pi32, "pcmpeqd")
__IA16_MMX_BINARY(_mm_cmpgt_pi8, "pcmpgtb")
__IA16_MMX_BINARY(_mm_cmpgt_pi16, "pcmpgtw")
__IA16_MMX_BINARY(_mm_cmpgt_pi32, "pcmpgtd")

/* Variable-count shifts. */
__IA16_MMX_BINARY(_mm_sll_pi16, "psllw")
__IA16_MMX_BINARY(_mm_sll_pi32, "pslld")
__IA16_MMX_BINARY(_mm_sll_si64, "psllq")
__IA16_MMX_BINARY(_mm_sra_pi16, "psraw")
__IA16_MMX_BINARY(_mm_sra_pi32, "psrad")
__IA16_MMX_BINARY(_mm_srl_pi16, "psrlw")
__IA16_MMX_BINARY(_mm_srl_pi32, "psrld")
__IA16_MMX_BINARY(_mm_srl_si64, "psrlq")

__IA16_MMX_FN __m64 __ia16_mmx_count(unsigned short __count) {
  return (__m64)(__extension__ __v1du){(unsigned long long)__count};
}

/*
 * The immediate-form API is kept source-compatible.  Using the variable-count
 * encoding here avoids requiring an inline function parameter to satisfy an
 * `i` constraint before inlining; the generated instruction is still baseline
 * Pentium MMX and has identical architectural results.
 */
__IA16_MMX_FN __m64 _mm_slli_pi16(__m64 __m, int __count) {
  return _mm_sll_pi16(__m, __ia16_mmx_count((unsigned short)__count));
}
__IA16_MMX_FN __m64 _mm_slli_pi32(__m64 __m, int __count) {
  return _mm_sll_pi32(__m, __ia16_mmx_count((unsigned short)__count));
}
__IA16_MMX_FN __m64 _mm_slli_si64(__m64 __m, int __count) {
  return _mm_sll_si64(__m, __ia16_mmx_count((unsigned short)__count));
}
__IA16_MMX_FN __m64 _mm_srai_pi16(__m64 __m, int __count) {
  return _mm_sra_pi16(__m, __ia16_mmx_count((unsigned short)__count));
}
__IA16_MMX_FN __m64 _mm_srai_pi32(__m64 __m, int __count) {
  return _mm_sra_pi32(__m, __ia16_mmx_count((unsigned short)__count));
}
__IA16_MMX_FN __m64 _mm_srli_pi16(__m64 __m, int __count) {
  return _mm_srl_pi16(__m, __ia16_mmx_count((unsigned short)__count));
}
__IA16_MMX_FN __m64 _mm_srli_pi32(__m64 __m, int __count) {
  return _mm_srl_pi32(__m, __ia16_mmx_count((unsigned short)__count));
}
__IA16_MMX_FN __m64 _mm_srli_si64(__m64 __m, int __count) {
  return _mm_srl_si64(__m, __ia16_mmx_count((unsigned short)__count));
}

/* Microsoft/Intel legacy aliases retained by the historical Clang header. */
#define _m_empty _mm_empty
#define _m_from_int _mm_cvtsi32_si64
#define _m_to_int _mm_cvtsi64_si32
#define _m_from_int64 _mm_cvtsi64_m64
#define _m_to_int64 _mm_cvtm64_si64
#define _m_packsswb _mm_packs_pi16
#define _m_packssdw _mm_packs_pi32
#define _m_packuswb _mm_packs_pu16
#define _m_punpckhbw _mm_unpackhi_pi8
#define _m_punpckhwd _mm_unpackhi_pi16
#define _m_punpckhdq _mm_unpackhi_pi32
#define _m_punpcklbw _mm_unpacklo_pi8
#define _m_punpcklwd _mm_unpacklo_pi16
#define _m_punpckldq _mm_unpacklo_pi32
#define _m_paddb _mm_add_pi8
#define _m_paddw _mm_add_pi16
#define _m_paddd _mm_add_pi32
#define _m_paddsb _mm_adds_pi8
#define _m_paddsw _mm_adds_pi16
#define _m_paddusb _mm_adds_pu8
#define _m_paddusw _mm_adds_pu16
#define _m_psubb _mm_sub_pi8
#define _m_psubw _mm_sub_pi16
#define _m_psubd _mm_sub_pi32
#define _m_psubsb _mm_subs_pi8
#define _m_psubsw _mm_subs_pi16
#define _m_psubusb _mm_subs_pu8
#define _m_psubusw _mm_subs_pu16
#define _m_pmaddwd _mm_madd_pi16
#define _m_pmulhw _mm_mulhi_pi16
#define _m_pmullw _mm_mullo_pi16
#define _m_pand _mm_and_si64
#define _m_pandn _mm_andnot_si64
#define _m_por _mm_or_si64
#define _m_pxor _mm_xor_si64
#define _m_pcmpeqb _mm_cmpeq_pi8
#define _m_pcmpeqw _mm_cmpeq_pi16
#define _m_pcmpeqd _mm_cmpeq_pi32
#define _m_pcmpgtb _mm_cmpgt_pi8
#define _m_pcmpgtw _mm_cmpgt_pi16
#define _m_pcmpgtd _mm_cmpgt_pi32
#define _m_psllw _mm_sll_pi16
#define _m_pslld _mm_sll_pi32
#define _m_psllq _mm_sll_si64
#define _m_psllwi _mm_slli_pi16
#define _m_pslldi _mm_slli_pi32
#define _m_psllqi _mm_slli_si64
#define _m_psraw _mm_sra_pi16
#define _m_psrad _mm_sra_pi32
#define _m_psrawi _mm_srai_pi16
#define _m_psradi _mm_srai_pi32
#define _m_psrlw _mm_srl_pi16
#define _m_psrld _mm_srl_pi32
#define _m_psrlq _mm_srl_si64
#define _m_psrlwi _mm_srli_pi16
#define _m_psrldi _mm_srli_pi32
#define _m_psrlqi _mm_srli_si64

#undef __IA16_MMX_BINARY
#undef __IA16_MMX_FN

#endif /* __MMINTRIN_H */
