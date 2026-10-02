/* Guest oracle for explicit M68040/68882 inline-assembly FPU operations.
 * Ordinary C floating-point expressions remain outside this slice.
 * Long double and extended-memory ABI behavior are also outside this test.
 */

static __attribute__((noinline)) float fpu_move_f(float value) {
  float result;
  __asm__ volatile("fmove.x %1, %0" : "=f"(result) : "f"(value));
  return result;
}

static __attribute__((noinline)) double fpu_move_d(double value) {
  double result;
  __asm__ volatile("fmove.x %1, %0" : "=f"(result) : "f"(value));
  return result;
}

#define DEFINE_F32_OP(name, opcode)                                      \
  static __attribute__((noinline)) float fpu_##name##_f(float left,     \
                                                          float right) { \
    __asm__ volatile(opcode " %1, %0" : "+f"(left) : "f"(right));       \
    return left;                                                         \
  }

#define DEFINE_F64_OP(name, opcode)                                       \
  static __attribute__((noinline)) double fpu_##name##_d(double left,    \
                                                           double right) {\
    __asm__ volatile(opcode " %1, %0" : "+f"(left) : "f"(right));        \
    return left;                                                          \
  }

DEFINE_F32_OP(add, "fadd.x")
DEFINE_F32_OP(sub, "fsub.x")
DEFINE_F32_OP(mul, "fmul.x")
DEFINE_F32_OP(div, "fdiv.x")
DEFINE_F64_OP(add, "fadd.x")
DEFINE_F64_OP(sub, "fsub.x")
DEFINE_F64_OP(mul, "fmul.x")
DEFINE_F64_OP(div, "fdiv.x")

/* Exercise all NeXT callee-saved FPU registers through a compiler-emitted
 * clobber. The assembly caller seeds FP2-FP7 and verifies they survive.
 */
void native_fpu_clobber_fp2_to_fp7(void) {
  __asm__ volatile("fmove.x %%fp0, %%fp2\n\t"
                   "fmove.x %%fp0, %%fp3\n\t"
                   "fmove.x %%fp0, %%fp4\n\t"
                   "fmove.x %%fp0, %%fp5\n\t"
                   "fmove.x %%fp0, %%fp6\n\t"
                   "fmove.x %%fp0, %%fp7"
                   :
                   :
                   : "fp2", "fp3", "fp4", "fp5", "fp6", "fp7");
}

/* Keep ten FP values live across their initial loads. The target has eight
 * FPRs, so the allocator must spill at least some values through typed
 * double-width storage before the inline-assembly additions consume them.
 */
static __attribute__((noinline)) double
fpu_pressure_sum(const double *values) {
  double v0, v1, v2, v3, v4, v5, v6, v7, v8, v9;
  __asm__ volatile("fmove.x %1, %0" : "=f"(v0) : "f"(values[0]));
  __asm__ volatile("fmove.x %1, %0" : "=f"(v1) : "f"(values[1]));
  __asm__ volatile("fmove.x %1, %0" : "=f"(v2) : "f"(values[2]));
  __asm__ volatile("fmove.x %1, %0" : "=f"(v3) : "f"(values[3]));
  __asm__ volatile("fmove.x %1, %0" : "=f"(v4) : "f"(values[4]));
  __asm__ volatile("fmove.x %1, %0" : "=f"(v5) : "f"(values[5]));
  __asm__ volatile("fmove.x %1, %0" : "=f"(v6) : "f"(values[6]));
  __asm__ volatile("fmove.x %1, %0" : "=f"(v7) : "f"(values[7]));
  __asm__ volatile("fmove.x %1, %0" : "=f"(v8) : "f"(values[8]));
  __asm__ volatile("fmove.x %1, %0" : "=f"(v9) : "f"(values[9]));
  __asm__ volatile("" ::: "memory");
  __asm__ volatile("fadd.x %1, %0" : "+f"(v0) : "f"(v1));
  __asm__ volatile("fadd.x %1, %0" : "+f"(v0) : "f"(v2));
  __asm__ volatile("fadd.x %1, %0" : "+f"(v0) : "f"(v3));
  __asm__ volatile("fadd.x %1, %0" : "+f"(v0) : "f"(v4));
  __asm__ volatile("fadd.x %1, %0" : "+f"(v0) : "f"(v5));
  __asm__ volatile("fadd.x %1, %0" : "+f"(v0) : "f"(v6));
  __asm__ volatile("fadd.x %1, %0" : "+f"(v0) : "f"(v7));
  __asm__ volatile("fadd.x %1, %0" : "+f"(v0) : "f"(v8));
  __asm__ volatile("fadd.x %1, %0" : "+f"(v0) : "f"(v9));
  return v0;
}

/* Independent assembly oracles for NeXT's stack-argument, D0/D0:D1 scalar
 * ABI and for FP2-FP7 callee-save behavior.
 */
extern float native_fpu_abi_return_float(void);
extern double native_fpu_abi_return_double(void);
extern int native_fpu_abi_check_float_arg(float value);
extern int native_fpu_abi_check_double_arg(double value);
extern int native_fpu_callee_saved_test(void);

static unsigned long float_word(float value) {
  union {
    float f;
    unsigned long word;
  } bits;
  bits.f = value;
  return bits.word;
}

static int double_words_match(double value, unsigned long high,
                              unsigned long low) {
  union {
    double d;
    unsigned long word[2];
  } bits;
  bits.d = value;
  return bits.word[0] == high && bits.word[1] == low;
}

struct __attribute__((packed)) double_guard {
  unsigned long before;
  double value;
  unsigned long after;
};

int main(void) {
  volatile float fa = 1.5f;
  volatile float fb = 2.25f;
  volatile double da = 1.5;
  volatile double db = 2.25;
  volatile struct double_guard guarded;
  static const double pressure_values[10] = {
      1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0};

  if (sizeof(float) != 4 || sizeof(double) != 8 || sizeof(unsigned long) != 4)
    return 1;

  if (float_word(fpu_move_f(fa)) != 0x3fc00000UL ||
      !double_words_match(fpu_move_d(da), 0x3ff80000UL, 0))
    return 2;

  if (float_word(fpu_add_f(fa, fb)) != 0x40700000UL ||
      float_word(fpu_sub_f(5.5f, 2.25f)) != 0x40500000UL ||
      float_word(fpu_mul_f(fa, 2.25f)) != 0x40580000UL ||
      float_word(fpu_div_f(7.5f, 2.5f)) != 0x40400000UL)
    return 3;

  if (!double_words_match(fpu_add_d(da, db), 0x400e0000UL, 0) ||
      !double_words_match(fpu_sub_d(5.5, 2.25), 0x400a0000UL, 0) ||
      !double_words_match(fpu_mul_d(da, 2.25), 0x400b0000UL, 0) ||
      !double_words_match(fpu_div_d(7.5, 2.5), 0x40080000UL, 0))
    return 4;

  /* The default FPCR round-to-nearest mode must round these ties to even
   * when the f32/f64 result is materialized through its declared type.
   */
  if (float_word(fpu_add_f(16777216.0f, 1.0f)) != 0x4b800000UL ||
      !double_words_match(fpu_add_d(9007199254740992.0, 1.0),
                          0x43400000UL, 0))
    return 5;

  /* A double result is eight bytes; an extended-format spill would overwrite
   * the following canary if it stores twelve bytes.
   */
  guarded.before = 0x13579bdfUL;
  guarded.after = 0x2468ace0UL;
  guarded.value = fpu_add_d(da, db);
  if (!double_words_match(guarded.value, 0x400e0000UL, 0) ||
      guarded.before != 0x13579bdfUL || guarded.after != 0x2468ace0UL)
    return 6;

  if (!double_words_match(fpu_pressure_sum(pressure_values),
                          0x404b8000UL, 0))
    return 7;

  if (float_word(native_fpu_abi_return_float()) != 0x3fc00000UL ||
      !double_words_match(native_fpu_abi_return_double(), 0x3ff80000UL, 0) ||
      native_fpu_abi_check_float_arg(1.5f) != 0 ||
      native_fpu_abi_check_double_arg(1.5) != 0)
    return 8;

  if (native_fpu_callee_saved_test() != 0)
    return 9;

  return 0;
}
