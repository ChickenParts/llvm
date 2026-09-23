// Open Watcom half of the mixed-toolchain real-mode fixture.
#include "shared.h"

unsigned short w_bx(unsigned short a) { return a + 7; }
unsigned short w_pair(unsigned short a, unsigned short b) { return a - b; }
unsigned short w_dx(void) { return 1234; }
unsigned short w_caller(unsigned short a, unsigned short b) { return a + 3 * b; }
unsigned short w_routine(unsigned short a, unsigned short b) { return a + 5 * b; }

unsigned long __watcall w_long_mixed(unsigned short a, unsigned long b,
                                     unsigned short c) {
#ifdef BAD_WATCOM_LONG_PAIR
  return a + b + c + 0x10000UL;
#else
  return a + b + c;
#endif
}

unsigned long __watcall w_long_spill(unsigned short a, unsigned short b,
                                     unsigned short c, unsigned long d,
                                     unsigned short e) {
  return a + b + c + d + e;
}

unsigned long long __watcall w_i64_after_one_short(unsigned short prefix,
                                                   unsigned long long value,
                                                   unsigned short tail) {
#ifdef BAD_WATCOM_I64_SPILL_ARGUMENT
  value ^= 1ULL;
#endif
  return (value ^ 0x1122334455667788ULL) + prefix + tail;
}

unsigned long long __watcall w_i64_after_two_shorts(unsigned short prefix0,
                                                    unsigned short prefix1,
                                                    unsigned long long value,
                                                    unsigned short tail) {
#ifdef BAD_WATCOM_I64_SPILL_ARGUMENT
  value ^= 1ULL;
#endif
  return value + 0x0102030405060708ULL + prefix0 + prefix1 + tail;
}

unsigned long long __watcall w_i64_after_three_shorts(unsigned short prefix0,
                                                      unsigned short prefix1,
                                                      unsigned short prefix2,
                                                      unsigned long long value,
                                                      unsigned short tail) {
#ifdef BAD_WATCOM_I64_SPILL_ARGUMENT
  value ^= 1ULL;
#endif
  return (value ^ 0x8877665544332211ULL) + prefix0 + prefix1 + prefix2 + tail;
}

unsigned long long __watcall w_two_i64(unsigned long long first,
                                       unsigned long long second) {
#ifdef BAD_WATCOM_I64_SPILL_ARGUMENT
  first ^= 1ULL;
#endif
  return first + (second ^ 0x13579bdf2468ace0ULL);
}

unsigned long long __watcall w_short_two_i64(unsigned short prefix,
                                             unsigned long long first,
                                             unsigned long long second,
                                             unsigned short tail) {
#ifdef BAD_WATCOM_I64_SPILL_ARGUMENT
  first ^= 1ULL;
#endif
  return first + (second ^ 0x2468ace013579bdfULL) + prefix + tail;
}

unsigned long long __watcall w_transform64(unsigned long long value) {
#ifdef BAD_WATCOM_I64_TRANSFORM
  return (value ^ 0x13579bdf2468ace0ULL) ^ 1ULL;
#else
  return value ^ 0x13579bdf2468ace0ULL;
#endif
}

unsigned long long __watcall w_constant64(void) {
#ifdef BAD_WATCOM_I64_CONSTANT
  return 0x0123456789abcdeeULL;
#else
  return 0x0123456789abcdefULL;
#endif
}

unsigned short w_symbol_data = 0x2468;

unsigned short w_far_data = 0x89ab;

unsigned short __watcall w_far_pointer(unsigned short prefix,
                                       far_u16_ptr pointer) {
#ifdef BAD_WATCOM_FAR_POINTER_RESULT
  return prefix + *pointer + 1;
#else
  return prefix + *pointer;
#endif
}

// The third WatCall scalar lives in DX. Keep it live across the LLVM call to
// verify that the callee preserves DX when only AX and BX:CX are assigned.
unsigned short __watcall w_far_pointer_multiply_caller(
    unsigned short prefix, far_u16_ptr pointer, unsigned short seed) {
  return l_far_pointer_multiply(prefix, pointer) + seed;
}

unsigned short __watcall w_symbol_call(unsigned short value) {
  return (value ^ 0xa5a5) + w_symbol_data;
}

unsigned short w_aux_symbol(unsigned short value) { return value + 0x1234; }

unsigned short w_driver(void) {
  if (l_cdecl_named(7, 11) != 84 ||
      l_stdcall_named(7, 11) != 106) return 1;

  return (l_bx(35) != 42) | ((l_pair(100, 31) != 69) << 1) |
         ((l_dx() != 1234) << 2) | ((l_caller(7, 11) != 40) << 3) |
         ((l_routine(7, 11) != 62) << 4) |
         ((l_long_mixed(0x1357, 0x89abcdefUL, 0x2468) != 0x89ac05aeUL) << 5) |
         ((l_long_spill(0x1111, 0x2222, 0x3333, 0x44556677UL, 0x5555) !=
           0x44562232UL)
          << 6) |
         ((l_transform64(0xfedcba9876543210ULL) != 0xed8b2147523c9ef0ULL)
          << 7) |
         ((l_constant64() != 0x0123456789abcdefULL) << 8) |
         ((l_i64_after_one_short(0x1357, 0x0123456789abcdefULL, 0x2468) !=
           0x10017623dccdf226ULL)
          << 9) |
         ((l_i64_after_two_shorts(0x1111, 0x2222, 0x4567569b68ac79bdULL,
                                  0x3333) != 0x4669599f6db2e72bULL)
          << 10) |
         ((l_i64_after_three_shorts(0x1111, 0x2222, 0x3333,
                                    0xfedcba9876543210ULL,
                                    0x4444) != 0x76abdccd3267baabULL)
          << 11) |
         ((l_two_i64(0x0123456789abcdefULL, 0xfedcba9876543210ULL) !=
           0xeeae66aedbe86cdfULL)
          << 12) |
         ((l_short_two_i64(0x5555, 0x4567569b68ac79bdULL, 0x678967bd8ace9bdfULL,
                           0xabcd) != 0x894921f902467adfULL)
          << 13) |
         (((l_symbol_call(0x4321) != 0x2cdb) ||
           (l_aux_symbol(0x1234) != 0x3579))
          << 14) |
         (((l_symbol_data != 0x1357) ||
           (l_far_pointer(0x3579, (far_u16_ptr)&l_far_data) !=
            (0x3579 + 0x1357)))
          << 15);
}

void w_si(void) { __asm { mov si,0 } }

unsigned short w_mul(unsigned short a) { return a * a; }

// Real Watcom caller with explicit incoming-register sentinels. Keep the call
// and checks in one asm block so optimization cannot relocate either sentinel.
unsigned short w_pressure(void) {
  unsigned short result;
  __asm {
    mov bx,123
    mov dx,1234h
    mov cx,2468h
    call l_mul
    cmp ax,15129
    jne pressure_bad
    cmp dx,1234h
    jne pressure_bad
    cmp cx,2468h
    jne pressure_bad
    mov ax,3456h
    mov bx,7
    push bx
    mov bx,123
    push bx
    call l_dxmul
    cmp ax,3456h
    jne pressure_bad
    cmp dx,861
    jne pressure_bad
    xor ax,ax
    jmp pressure_done
  pressure_bad:
    mov ax,1
  pressure_done:
    mov result,ax
  }
  return result;
}

unsigned short w_dxmul(unsigned short a, unsigned short b) { return a * b; }

unsigned short __cdecl w_cdecl_named(unsigned short a, unsigned short b) {
#ifdef BAD_WATCOM_CDECL
 return a + 3 * b + 1;
#else
 return a + 3 * b;
#endif
}

unsigned short __stdcall w_stdcall_named(unsigned short a, unsigned short b) {
#ifdef BAD_WATCOM_STDCALL
 return a + 5 * b + 1;
#else
 return a + 5 * b;
#endif
}
