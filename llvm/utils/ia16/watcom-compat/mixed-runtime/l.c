// LLVM half of the mixed-toolchain real-mode fixture.
#include "shared.h"

unsigned short l_bx(unsigned short a) { return a + 7; }
unsigned short l_pair(unsigned short a, unsigned short b) { return a - b; }
unsigned short l_dx(void) { return 1234; }
unsigned short l_caller(unsigned short a, unsigned short b) { return a + 3 * b; }
unsigned short l_routine(unsigned short a, unsigned short b) { return a + 5 * b; }

unsigned long __watcall l_long_mixed(unsigned short a, unsigned long b,
                                     unsigned short c) {
#ifdef BAD_LLVM_LONG_PAIR
  return a + b + c + 0x10000UL;
#else
  return a + b + c;
#endif
}

unsigned long __watcall l_long_spill(unsigned short a, unsigned short b,
                                     unsigned short c, unsigned long d,
                                     unsigned short e) {
  return a + b + c + d + e;
}

unsigned long long __watcall l_i64_after_one_short(unsigned short prefix,
                                                   unsigned long long value,
                                                   unsigned short tail) {
#ifdef BAD_LLVM_I64_SPILL_ARGUMENT
  value ^= 1ULL;
#endif
  return (value ^ 0x1122334455667788ULL) + prefix + tail;
}

unsigned long long __watcall l_i64_after_two_shorts(unsigned short prefix0,
                                                    unsigned short prefix1,
                                                    unsigned long long value,
                                                    unsigned short tail) {
#ifdef BAD_LLVM_I64_SPILL_ARGUMENT
  value ^= 1ULL;
#endif
  return value + 0x0102030405060708ULL + prefix0 + prefix1 + tail;
}

unsigned long long __watcall l_i64_after_three_shorts(unsigned short prefix0,
                                                      unsigned short prefix1,
                                                      unsigned short prefix2,
                                                      unsigned long long value,
                                                      unsigned short tail) {
#ifdef BAD_LLVM_I64_SPILL_ARGUMENT
  value ^= 1ULL;
#endif
  return (value ^ 0x8877665544332211ULL) + prefix0 + prefix1 + prefix2 + tail;
}

unsigned long long __watcall l_two_i64(unsigned long long first,
                                       unsigned long long second) {
#ifdef BAD_LLVM_I64_SPILL_ARGUMENT
  first ^= 1ULL;
#endif
  return first + (second ^ 0x13579bdf2468ace0ULL);
}

unsigned long long __watcall l_short_two_i64(unsigned short prefix,
                                             unsigned long long first,
                                             unsigned long long second,
                                             unsigned short tail) {
#ifdef BAD_LLVM_I64_SPILL_ARGUMENT
  first ^= 1ULL;
#endif
  return first + (second ^ 0x2468ace013579bdfULL) + prefix + tail;
}

unsigned long long __watcall l_transform64(unsigned long long value) {
#ifdef BAD_LLVM_I64_TRANSFORM
  return (value ^ 0x13579bdf2468ace0ULL) ^ 1ULL;
#else
  return value ^ 0x13579bdf2468ace0ULL;
#endif
}

unsigned long long __watcall l_constant64(void) {
#ifdef BAD_LLVM_I64_CONSTANT
  return 0x0123456789abcdeeULL;
#else
  return 0x0123456789abcdefULL;
#endif
}

unsigned short l_symbol_data = 0x1357;

unsigned short l_far_data = 0x1357;

unsigned short __watcall l_far_pointer(unsigned short prefix,
                                       far_u16_ptr pointer) {
#ifdef BAD_LLVM_FAR_POINTER_RESULT
  return prefix + *pointer + 1;
#else
  return prefix + *pointer;
#endif
}

#ifndef OMIT_LLVM_WATCALL_UNUSED_DX_TARGET
unsigned short __watcall l_far_pointer_multiply(unsigned short prefix,
                                               far_u16_ptr pointer) {
  unsigned short value = *pointer;
  return prefix + value * 1234u + (value + 7u) * 33u;
}
#endif

unsigned short __watcall l_symbol_call(unsigned short value) {
  return (value ^ 0x5aa5) + l_symbol_data;
}

unsigned short l_aux_symbol(unsigned short value) { return value + 0x2345; }

unsigned short l_driver(void) {
  if (w_cdecl_named(7, 11) != 40 ||
      w_stdcall_named(7, 11) != 62) return 1;

  return (w_bx(35) != 42) | ((w_pair(100, 31) != 69) << 1) |
         ((w_dx() != 1234) << 2) | ((w_caller(7, 11) != 40) << 3) |
         ((w_routine(7, 11) != 62) << 4) |
         ((w_long_mixed(0x1357, 0x89abcdefUL, 0x2468) != 0x89ac05aeUL) << 5) |
         ((w_long_spill(0x1111, 0x2222, 0x3333, 0x44556677UL, 0x5555) !=
           0x44562232UL)
          << 6) |
         ((w_transform64(0xfedcba9876543210ULL) != 0xed8b2147523c9ef0ULL)
          << 7) |
         ((w_constant64() != 0x0123456789abcdefULL) << 8) |
         ((w_i64_after_one_short(0x1357, 0x0123456789abcdefULL, 0x2468) !=
           0x10017623dccdf226ULL)
          << 9) |
         ((w_i64_after_two_shorts(0x1111, 0x2222, 0x4567569b68ac79bdULL,
                                  0x3333) != 0x4669599f6db2e72bULL)
          << 10) |
         ((w_i64_after_three_shorts(0x1111, 0x2222, 0x3333,
                                    0xfedcba9876543210ULL,
                                    0x4444) != 0x76abdccd3267baabULL)
          << 11) |
         ((w_two_i64(0x0123456789abcdefULL, 0xfedcba9876543210ULL) !=
           0xeeae66aedbe86cdfULL)
          << 12) |
         ((w_short_two_i64(0x5555, 0x4567569b68ac79bdULL, 0x678967bd8ace9bdfULL,
                           0xabcd) != 0x894921f902467adfULL)
          << 13) |
         (((w_symbol_call(0x1234) != 0xdbf9) ||
           (w_aux_symbol(0x4321) != 0x5555))
          << 14) |
         (((w_symbol_data != 0x2468) ||
           (w_far_pointer(0x2468, (far_u16_ptr)&w_far_data) !=
            (0x2468 + 0x89ab)))
          << 15) |
         (w_far_pointer_multiply_caller(0x2468, (far_u16_ptr)&l_far_data,
                                        0x0246) != 0xdf2a);
}

// A live SI value must survive a real Watcom callee that modifies SI.
unsigned short l_pressure(void) {
  register unsigned short live __asm__("si") = 0x1234;
  __asm__ volatile("" : "+r"(live));
  w_si();
  __asm__ volatile("" : "+r"(live));
  return live != 0x1234;
}

unsigned short l_mul(unsigned short a) {
  // CX and the implicit multiply high-half DX must both be preserved.
  __asm__ volatile("xorw %%cx, %%cx" ::: "cx");
  return a * a;
}

unsigned short l_reg_pressure(void) {
  register unsigned short live_dx __asm__("dx") = 0x1234;
  register unsigned short live_cx __asm__("cx") = 0x2468;
  unsigned short result;
  __asm__ volatile("" : "+r"(live_dx), "+r"(live_cx));
  result = w_mul(123);
  __asm__ volatile("" : "+r"(live_dx), "+r"(live_cx));
  if (result != 15129 || live_dx != 0x1234 || live_cx != 0x2468)
    return 1;
  register unsigned short live_ax __asm__("ax") = 0x3456;
  __asm__ volatile("" : "+r"(live_ax));
  result = w_dxmul(123, 7);
  __asm__ volatile("" : "+r"(live_ax));
  return result != 861 || live_ax != 0x3456;
}

unsigned short l_dxmul(unsigned short a, unsigned short b) { return a * b; }

unsigned short __cdecl l_cdecl_named(unsigned short a, unsigned short b) {
#ifdef BAD_LLVM_CDECL
 return a + 7 * b + 1;
#else
 return a + 7 * b;
#endif
}

unsigned short __stdcall l_stdcall_named(unsigned short a, unsigned short b) {
#ifdef BAD_LLVM_STDCALL
 return a + 9 * b + 1;
#else
 return a + 9 * b;
#endif
}
