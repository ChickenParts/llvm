/*
 * Deliberately freestanding IA-16 compiler-matrix corpus.
 *
 * The matrix runner supplies EXPECT_DATA_PTR_SIZE and EXPECT_CODE_PTR_SIZE for
 * each memory model.  Keep this source independent of libc so every cell tests
 * the compiler/backend/object writer rather than a host sysroot.
 */

typedef signed char i8;
typedef unsigned char u8;
typedef short i16;
typedef unsigned short u16;
typedef long i32;
typedef unsigned long u32;
typedef long long i64;
typedef unsigned long long u64;

typedef void (*code_ptr_t)(void);

_Static_assert(sizeof(i8) == 1, "i8 width");
_Static_assert(sizeof(i16) == 2, "i16 width");
_Static_assert(sizeof(i32) == 4, "i32 width");
_Static_assert(sizeof(i64) == 8, "i64 width");
_Static_assert(sizeof(void *) == EXPECT_DATA_PTR_SIZE, "default data pointer size");
_Static_assert(_Alignof(void *) == 2, "default data pointer alignment");
_Static_assert(sizeof(code_ptr_t) == EXPECT_CODE_PTR_SIZE, "default code pointer size");
_Static_assert(_Alignof(code_ptr_t) == 2, "default code pointer alignment");
_Static_assert(sizeof(void __far *) == 4, "far pointer size");
_Static_assert(_Alignof(void __far *) == 2, "far pointer alignment");
_Static_assert(sizeof(void __huge *) == 4, "huge pointer size");
_Static_assert(_Alignof(void __huge *) == 2, "huge pointer alignment");

struct aggregate {
  u8 tag;
  u16 word;
  u32 dword;
  u64 qword;
};

union pun {
  u32 value;
  u16 halves[2];
};

volatile u8 matrix_sink8;
volatile u16 matrix_sink16;
volatile u32 matrix_sink32;
volatile u64 matrix_sink64;
volatile float matrix_sink_float;
volatile double matrix_sink_double;
volatile long double matrix_sink_long_double;

void __far *matrix_far_null = (void __far *)0;
void __huge *matrix_huge_null = (void __huge *)0;

#if defined(IA16_MATRIX_USE_MMX)
volatile u64 matrix_sink_mmx;
u64 matrix_mmx_left = 0x0004000300020001ULL;
u64 matrix_mmx_right = 0x0008000700060005ULL;

__attribute__((noinline)) void matrix_mmx_add_words(void) {
  __asm__ volatile(
      "movq %1, %%mm0\n\t"
      "paddw %2, %%mm0\n\t"
      "movq %%mm0, %0\n\t"
      "emms"
      : "=m"(matrix_sink_mmx)
      : "m"(matrix_mmx_left), "m"(matrix_mmx_right)
      : "mm0", "memory");
}
#endif

__attribute__((noinline)) u16 matrix_near_leaf(u16 value) {
  return (u16)((value << 3) ^ (value >> 2) ^ 0x5a5aU);
}

__attribute__((noinline)) u32 matrix_u32_arithmetic(u32 a, u32 b) {
  return (a * 33UL) + (b / 7UL) - (a % 13UL);
}

__attribute__((noinline)) i32 matrix_i32_arithmetic(i32 a, i32 b) {
  i32 divisor = b ? b : 1;
  return (a * -17L) + (a / divisor) + (a % divisor);
}

__attribute__((noinline)) u64 matrix_u64_arithmetic(u64 a, u64 b) {
  u64 divisor = b ? b : 1;
  return (a << 19) ^ (a >> 11) ^ (a * b) ^ (a / divisor) ^ (a % divisor);
}

__attribute__((noinline)) i64 matrix_i64_arithmetic(i64 a, i64 b) {
  i64 divisor = b ? b : 1;
  return (a << 7) + (a >> 5) - (a / divisor) + (a % divisor);
}

__attribute__((noinline)) u16 matrix_switch(u16 value) {
  switch (value) {
  case 0:
    return 0x0101;
  case 1:
    return 0x0202;
  case 7:
    return 0x0707;
  case 31:
    return 0x3131;
  case 255:
    return 0x5555;
  default:
    return (u16)(value ^ 0xa55aU);
  }
}

__attribute__((noinline)) struct aggregate
matrix_aggregate(struct aggregate left, struct aggregate right) {
  struct aggregate result;
  result.tag = (u8)(left.tag ^ right.tag);
  result.word = (u16)(left.word + right.word);
  result.dword = left.dword ^ right.dword;
  result.qword = left.qword + right.qword;
  return result;
}

__attribute__((noinline)) u16 matrix_indirect(u16 (*function)(u16), u16 value) {
  return function(value);
}

// va_start requires the final named parameter to survive default promotions.
__attribute__((noinline)) u16 matrix_varargs(int count, ...) {
  __builtin_va_list args;
  u16 result = 0;
  u16 index;
  __builtin_va_start(args, count);
  for (index = 0; index < count; ++index)
    result = (u16)(result + (u16)__builtin_va_arg(args, int));
  __builtin_va_end(args);
  return result;
}

__attribute__((noinline)) void matrix_far_copy(u8 __far *destination,
                                                const u8 __far *source,
                                                u16 count) {
  while (count--) {
    *destination++ = *source++;
  }
}

__attribute__((noinline)) void matrix_huge_copy(u8 __huge *destination,
                                                 const u8 __huge *source,
                                                 u32 count) {
  while (count--) {
    *destination++ = *source++;
  }
}

__attribute__((noinline)) u16 matrix_far_compare(const u8 __far *left,
                                                  const u8 __far *right) {
  return (u16)(left == right);
}

__attribute__((noinline)) u16 matrix_huge_compare(const u8 __huge *left,
                                                   const u8 __huge *right) {
  return (u16)(left < right);
}

__attribute__((noinline)) float matrix_float(float a, float b) {
  return (a * b) + (a / (b + 1.0f));
}

__attribute__((noinline)) double matrix_double(double a, double b) {
  return (a * b) - (a / (b + 1.0));
}

__attribute__((noinline)) long double
matrix_long_double(long double a, long double b) {
  return (a * b) + (a / (b + 1.0L));
}

__attribute__((noinline)) u32 matrix_far_round_trip(void __far *pointer) {
  return (u32)pointer;
}

__attribute__((noinline)) void __far *matrix_far_from_integer(u32 value) {
  return (void __far *)value;
}

__attribute__((noinline)) u32 matrix_huge_round_trip(void __huge *pointer) {
  return (u32)pointer;
}

__attribute__((noinline)) void __huge *matrix_huge_from_integer(u32 value) {
  return (void __huge *)value;
}

int __pascal matrix_pascal(int a, int b, int c) { return a + b + c; }
int __stdcall matrix_stdcall(int a, int b) { return a - b; }
int __watcall matrix_watcall(u16 a, u16 b, u16 c, u16 d, u16 e) {
  return (int)(a + b + c + d + e);
}

__attribute__((noinline)) void matrix_dynamic_stack(u16 count) {
  volatile u8 *bytes = (volatile u8 *)__builtin_alloca((unsigned)count + 17U);
  bytes[0] = (u8)count;
  bytes[count] = (u8)(count >> 8);
  matrix_sink8 = bytes[0];
}

void matrix_entry(u16 seed, void *near_pointer, void __far *far_pointer,
                  void __huge *huge_pointer) {
  struct aggregate left = {(u8)seed, seed, (u32)seed * 0x01010101UL,
                           (u64)seed * 0x0101010101010101ULL};
  struct aggregate right = {(u8)(seed >> 1), (u16)(seed ^ 0xaaaaU),
                            (u32)seed << 16, (u64)seed << 32};
  struct aggregate result = matrix_aggregate(left, right);
  union pun split;

  split.value = result.dword;
  matrix_sink8 = result.tag;
  matrix_sink16 = (u16)(result.word + matrix_switch(seed) +
                        matrix_indirect(matrix_near_leaf, seed) +
                        matrix_varargs(3, 1, 2, 3));
  matrix_sink32 = matrix_u32_arithmetic(result.dword, (u32)seed + 1UL) +
                  (u32)matrix_i32_arithmetic((i32)result.dword,
                                             (i32)seed + 1L) +
                  split.halves[0] + split.halves[1];
  matrix_sink64 = matrix_u64_arithmetic(result.qword, (u64)seed + 1ULL) +
                  (u64)matrix_i64_arithmetic((i64)result.qword,
                                             (i64)seed + 1LL);
  matrix_sink_float = matrix_float((float)seed, 3.0f);
  matrix_sink_double = matrix_double((double)seed, 7.0);
  matrix_sink_long_double = matrix_long_double((long double)seed, 11.0L);
  matrix_sink32 ^= matrix_far_round_trip(far_pointer);
  matrix_sink32 ^= matrix_huge_round_trip(huge_pointer);
  matrix_far_null = matrix_far_from_integer(matrix_sink32);
  matrix_huge_null = matrix_huge_from_integer(matrix_sink32);
  matrix_sink16 ^= (u16)(near_pointer != (void *)0);
  matrix_sink16 ^= (u16)(far_pointer != (void __far *)0);
  matrix_sink16 ^= (u16)(huge_pointer != (void __huge *)0);
  matrix_dynamic_stack((u16)(seed & 63U));
#if defined(IA16_MATRIX_USE_MMX)
  matrix_mmx_add_words();
#endif
}
