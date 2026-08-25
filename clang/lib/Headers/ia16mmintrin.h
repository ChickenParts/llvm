/*===---- ia16mmintrin.h - IA-16 MMX intrinsics --------------------------===
 *
 * Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * See https://llvm.org/LICENSE.txt for license information.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 *
 *===-----------------------------------------------------------------------===
 */

#ifndef __IA16MMINTRIN_H
#define __IA16MMINTRIN_H

#if !defined(__ia16__) && !defined(__IA16__)
#error "This header is only meant to be used on the IA-16 target"
#endif

/* Match the public guard used by mmintrin.h so either include order is safe. */
#ifndef __MMINTRIN_H
#define __MMINTRIN_H
#endif

typedef long long __m64
    __attribute__((__vector_size__(8), __aligned__(2)));

typedef long long __v1di
    __attribute__((__vector_size__(8), __aligned__(2)));
typedef long __v2si __attribute__((__vector_size__(8), __aligned__(2)));
typedef short __v4hi __attribute__((__vector_size__(8), __aligned__(2)));
typedef char __v8qi __attribute__((__vector_size__(8), __aligned__(2)));
typedef unsigned long long __v1du
    __attribute__((__vector_size__(8), __aligned__(2)));
typedef unsigned long __v2su
    __attribute__((__vector_size__(8), __aligned__(2)));
typedef unsigned short __v4hu
    __attribute__((__vector_size__(8), __aligned__(2)));
typedef unsigned char __v8qu
    __attribute__((__vector_size__(8), __aligned__(2)));
typedef signed char __v8qs
    __attribute__((__vector_size__(8), __aligned__(2)));

typedef union {
  __m64 m64;
  signed char i8[8];
  unsigned char u8[8];
  short i16[4];
  unsigned short u16[4];
  long i32[2];
  unsigned long u32[2];
  long long i64;
  unsigned long long u64;
} __ia16_mmx_value;

#define __IA16_MMX_FN_ATTRS                                                   \
  __attribute__((__always_inline__, __nodebug__, __target__("mmx")))

#define __IA16_MMX_BINARY(__name, __opcode)                                   \
  static __inline__ __m64 __IA16_MMX_FN_ATTRS __name(__m64 __left,            \
                                                      __m64 __right) {          \
    __m64 __result;                                                            \
    __asm__("movq %1, %%mm0\n\t" __opcode " %2, %%mm0\n\t"                 \
            "movq %%mm0, %0"                                                 \
            : "=m"(__result)                                                  \
            : "m"(__left), "m"(__right)                                     \
            : "mm0");                                                        \
    return __result;                                                           \
  }

#define __IA16_MMX_SHIFT(__name, __opcode)                                    \
  static __inline__ __m64 __IA16_MMX_FN_ATTRS __name(__m64 __value,           \
                                                      __m64 __count) {          \
    __m64 __result;                                                            \
    __asm__("movq %1, %%mm0\n\t" __opcode " %2, %%mm0\n\t"                 \
            "movq %%mm0, %0"                                                 \
            : "=m"(__result)                                                  \
            : "m"(__value), "m"(__count)                                    \
            : "mm0");                                                        \
    return __result;                                                           \
  }

static __inline__ void __IA16_MMX_FN_ATTRS _mm_empty(void) {
  __asm__ volatile("emms" ::: "memory");
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS _mm_setzero_si64(void) {
  __ia16_mmx_value __value;
  __value.u64 = 0;
  return __value.m64;
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS _mm_cvtsi32_si64(long __value) {
  __ia16_mmx_value __result;
  __result.i32[0] = __value;
  __result.i32[1] = 0;
  return __result.m64;
}

static __inline__ long __IA16_MMX_FN_ATTRS _mm_cvtsi64_si32(__m64 __value) {
  __ia16_mmx_value __result;
  __result.m64 = __value;
  return __result.i32[0];
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS
_mm_cvtsi64_m64(long long __value) {
  __ia16_mmx_value __result;
  __result.i64 = __value;
  return __result.m64;
}

static __inline__ long long __IA16_MMX_FN_ATTRS _mm_cvtm64_si64(__m64 __value) {
  __ia16_mmx_value __result;
  __result.m64 = __value;
  return __result.i64;
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS _mm_set_pi32(long __e1,
                                                         long __e0) {
  __ia16_mmx_value __value;
  __value.i32[0] = __e0;
  __value.i32[1] = __e1;
  return __value.m64;
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS _mm_setr_pi32(long __e0,
                                                          long __e1) {
  return _mm_set_pi32(__e1, __e0);
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS
_mm_set_pi16(short __e3, short __e2, short __e1, short __e0) {
  __ia16_mmx_value __value;
  __value.i16[0] = __e0;
  __value.i16[1] = __e1;
  __value.i16[2] = __e2;
  __value.i16[3] = __e3;
  return __value.m64;
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS
_mm_setr_pi16(short __e0, short __e1, short __e2, short __e3) {
  return _mm_set_pi16(__e3, __e2, __e1, __e0);
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS
_mm_set_pi8(signed char __e7, signed char __e6, signed char __e5,
            signed char __e4, signed char __e3, signed char __e2,
            signed char __e1, signed char __e0) {
  __ia16_mmx_value __value;
  __value.i8[0] = __e0;
  __value.i8[1] = __e1;
  __value.i8[2] = __e2;
  __value.i8[3] = __e3;
  __value.i8[4] = __e4;
  __value.i8[5] = __e5;
  __value.i8[6] = __e6;
  __value.i8[7] = __e7;
  return __value.m64;
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS
_mm_setr_pi8(signed char __e0, signed char __e1, signed char __e2,
             signed char __e3, signed char __e4, signed char __e5,
             signed char __e6, signed char __e7) {
  return _mm_set_pi8(__e7, __e6, __e5, __e4, __e3, __e2, __e1, __e0);
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS _mm_set1_pi32(long __value) {
  return _mm_set_pi32(__value, __value);
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS _mm_set1_pi16(short __value) {
  return _mm_set_pi16(__value, __value, __value, __value);
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS
_mm_set1_pi8(signed char __value) {
  return _mm_set_pi8(__value, __value, __value, __value, __value, __value,
                     __value, __value);
}

__IA16_MMX_BINARY(_mm_packs_pi16, "packsswb")
__IA16_MMX_BINARY(_mm_packs_pi32, "packssdw")
__IA16_MMX_BINARY(_mm_packs_pu16, "packuswb")
__IA16_MMX_BINARY(_mm_unpackhi_pi8, "punpckhbw")
__IA16_MMX_BINARY(_mm_unpackhi_pi16, "punpckhwd")
__IA16_MMX_BINARY(_mm_unpackhi_pi32, "punpckhdq")
__IA16_MMX_BINARY(_mm_unpacklo_pi8, "punpcklbw")
__IA16_MMX_BINARY(_mm_unpacklo_pi16, "punpcklwd")
__IA16_MMX_BINARY(_mm_unpacklo_pi32, "punpckldq")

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

__IA16_MMX_BINARY(_mm_madd_pi16, "pmaddwd")
__IA16_MMX_BINARY(_mm_mulhi_pi16, "pmulhw")
__IA16_MMX_BINARY(_mm_mullo_pi16, "pmullw")

__IA16_MMX_BINARY(_mm_and_si64, "pand")
__IA16_MMX_BINARY(_mm_andnot_si64, "pandn")
__IA16_MMX_BINARY(_mm_or_si64, "por")
__IA16_MMX_BINARY(_mm_xor_si64, "pxor")

__IA16_MMX_BINARY(_mm_cmpeq_pi8, "pcmpeqb")
__IA16_MMX_BINARY(_mm_cmpeq_pi16, "pcmpeqw")
__IA16_MMX_BINARY(_mm_cmpeq_pi32, "pcmpeqd")
__IA16_MMX_BINARY(_mm_cmpgt_pi8, "pcmpgtb")
__IA16_MMX_BINARY(_mm_cmpgt_pi16, "pcmpgtw")
__IA16_MMX_BINARY(_mm_cmpgt_pi32, "pcmpgtd")

__IA16_MMX_SHIFT(_mm_sll_pi16, "psllw")
__IA16_MMX_SHIFT(_mm_sll_pi32, "pslld")
__IA16_MMX_SHIFT(_mm_sll_si64, "psllq")
__IA16_MMX_SHIFT(_mm_sra_pi16, "psraw")
__IA16_MMX_SHIFT(_mm_sra_pi32, "psrad")
__IA16_MMX_SHIFT(_mm_srl_pi16, "psrlw")
__IA16_MMX_SHIFT(_mm_srl_pi32, "psrld")
__IA16_MMX_SHIFT(_mm_srl_si64, "psrlq")

static __inline__ __m64 __IA16_MMX_FN_ATTRS
__ia16_mmx_shift_count(unsigned short __count) {
  __ia16_mmx_value __value;
  __value.u64 = __count;
  return __value.m64;
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS _mm_slli_pi16(__m64 __value,
                                                           int __count) {
  return _mm_sll_pi16(__value, __ia16_mmx_shift_count((unsigned short)__count));
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS _mm_slli_pi32(__m64 __value,
                                                           int __count) {
  return _mm_sll_pi32(__value, __ia16_mmx_shift_count((unsigned short)__count));
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS _mm_slli_si64(__m64 __value,
                                                           int __count) {
  return _mm_sll_si64(__value, __ia16_mmx_shift_count((unsigned short)__count));
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS _mm_srai_pi16(__m64 __value,
                                                           int __count) {
  return _mm_sra_pi16(__value, __ia16_mmx_shift_count((unsigned short)__count));
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS _mm_srai_pi32(__m64 __value,
                                                           int __count) {
  return _mm_sra_pi32(__value, __ia16_mmx_shift_count((unsigned short)__count));
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS _mm_srli_pi16(__m64 __value,
                                                           int __count) {
  return _mm_srl_pi16(__value, __ia16_mmx_shift_count((unsigned short)__count));
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS _mm_srli_pi32(__m64 __value,
                                                           int __count) {
  return _mm_srl_pi32(__value, __ia16_mmx_shift_count((unsigned short)__count));
}

static __inline__ __m64 __IA16_MMX_FN_ATTRS _mm_srli_si64(__m64 __value,
                                                           int __count) {
  return _mm_srl_si64(__value, __ia16_mmx_shift_count((unsigned short)__count));
}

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
#define _m_psraw _mm_sra_pi16
#define _m_psrad _mm_sra_pi32
#define _m_psrlw _mm_srl_pi16
#define _m_psrld _mm_srl_pi32
#define _m_psrlq _mm_srl_si64
#define _m_psllwi _mm_slli_pi16
#define _m_pslldi _mm_slli_pi32
#define _m_psllqi _mm_slli_si64
#define _m_psrawi _mm_srai_pi16
#define _m_psradi _mm_srai_pi32
#define _m_psrlwi _mm_srli_pi16
#define _m_psrldi _mm_srli_pi32
#define _m_psrlqi _mm_srli_si64

#undef __IA16_MMX_BINARY
#undef __IA16_MMX_SHIFT
#undef __IA16_MMX_FN_ATTRS

#endif /* __IA16MMINTRIN_H */
