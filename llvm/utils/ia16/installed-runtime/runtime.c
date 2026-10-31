#include <unistd.h>

static volatile unsigned long long numerator = 0x123456789ULL;
static volatile unsigned long long denominator = 17;
static volatile double value = 1.5;
static _Thread_local volatile unsigned tls = 23;
static _Thread_local volatile unsigned zero_tls;
static unsigned initialized;
static int add_three(int x) { return x + 3; }
static int (*volatile callback)(int) = add_three;

__attribute__((constructor)) static void initialize(void) { initialized = 42; }

/* Explicit entry points keep the ASM providers observable with LTO too. */
extern long __ashlsi3(long, int), __ashrsi3(long, int);
extern unsigned long __lshrsi3(unsigned long, int);
extern long long __ashldi3(long long, int), __ashrdi3(long long, int);
extern unsigned long long __lshrdi3(unsigned long long, int);
extern long __mulsi3(long, long), __divsi3(long, long), __modsi3(long, long);
extern unsigned long __udivsi3(unsigned long, unsigned long), __umodsi3(unsigned long, unsigned long);
extern long long __muldi3(long long, long long), __divdi3(long long, long long), __moddi3(long long, long long);
extern unsigned long long __udivdi3(unsigned long long, unsigned long long), __umoddi3(unsigned long long, unsigned long long);
extern void __far *__far_memcpy(void __far *, const void __far *, unsigned);
extern long __fixdfsi(double), __fixsfsi(float);
extern unsigned long __fixunsdfsi(double), __fixunssfsi(float);
extern long long __fixdfdi(double), __fixsfdi(float);
extern unsigned long long __fixunsdfdi(double), __fixunssfdi(float);
extern double __floatsidf(long), __floatunsidf(unsigned long), __floatdidf(long long), __floatundidf(unsigned long long);
extern float __floatsisf(long), __floatunsisf(unsigned long), __floatdisf(long long), __floatundisf(unsigned long long);

static volatile long signed32 = -123456789L;
static volatile unsigned long unsigned32 = 0x87654321UL;
static volatile unsigned long dividend32 = 0xfedcba98UL, divisor32 = 0x12345UL;
static volatile long long signed64 = -0x123456789abcdefLL;
static volatile unsigned long long unsigned64 = 0x123456789abcdef0ULL;
static volatile unsigned shift = 7;
static volatile long divisor_signed32 = 12345, multiply32 = -1234567;
static volatile long long divisor_signed64 = 1234567, multiply64 = -0x12345678LL;
static volatile unsigned long long divisor64 = 0x12345ULL;
static volatile double positive_double = 12345.0, negative_double = -12345.0;
static volatile float positive_float = 12345.0f, negative_float = -12345.0f;
static volatile long conversion32 = -12345;
static volatile unsigned long conversion_unsigned32 = 12345;
static volatile long long conversion64 = -12345;
static volatile unsigned long long conversion_unsigned64 = 12345;
static const char copy_source[] = "abcdef";
static char copy_destination[8];

#define CHECK_HELPER(expression) do { \
  if (!(expression)) { \
    static const char error[] = "FAIL " #expression "\n"; \
    (void)write(1, error, sizeof(error) - 1); \
    okay = 0; \
  } \
} while (0)

static int check_helpers(void) {
  int okay = 1;
  CHECK_HELPER(__ashlsi3(unsigned32, shift) == (long)2996932736UL);
  CHECK_HELPER(__ashrsi3(signed32, shift) == -964507L);
  CHECK_HELPER(__lshrsi3(unsigned32, shift) == 17746566UL);
  CHECK_HELPER(__ashldi3(unsigned64, shift) == 1885667171979196416LL);
  CHECK_HELPER(__ashrdi3(signed64, shift) == -640511947003804LL);
  CHECK_HELPER(__lshrdi3(unsigned64, shift) == 10248191152060861ULL);
  CHECK_HELPER(__mulsi3(multiply32, 123) == -151851741L);
  CHECK_HELPER(__muldi3(multiply64, 0x10003LL) == -20016914563944LL);
  CHECK_HELPER(__divsi3(signed32, divisor_signed32) == -10000L);
  CHECK_HELPER(__modsi3(signed32, divisor_signed32) == -6789L);
  CHECK_HELPER(__udivsi3(dividend32, divisor32) == 57344UL);
  CHECK_HELPER(__umodsi3(dividend32, divisor32) == 23192UL);
  CHECK_HELPER(__divdi3(signed64, divisor_signed64) == -66408327143LL);
  CHECK_HELPER(__moddi3(signed64, divisor_signed64) == -534814LL);
  CHECK_HELPER(__udivdi3(unsigned64, divisor64) == 17592281465349ULL);
  CHECK_HELPER(__umoddi3(unsigned64, divisor64) == 42135ULL);
  CHECK_HELPER(__fixdfsi(negative_double) == -12345L);
  CHECK_HELPER(__fixsfsi(negative_float) == -12345L);
  CHECK_HELPER(__fixunsdfsi(positive_double) == 12345UL);
  CHECK_HELPER(__fixunssfsi(positive_float) == 12345UL);
  CHECK_HELPER(__fixdfdi(negative_double) == -12345LL);
  CHECK_HELPER(__fixsfdi(negative_float) == -12345LL);
  CHECK_HELPER(__fixunsdfdi(positive_double) == 12345ULL);
  CHECK_HELPER(__fixunssfdi(positive_float) == 12345ULL);
  CHECK_HELPER(__floatsidf(conversion32) == -12345.0);
  CHECK_HELPER(__floatsisf(conversion32) == -12345.0f);
  CHECK_HELPER(__floatunsidf(conversion_unsigned32) == 12345.0);
  CHECK_HELPER(__floatunsisf(conversion_unsigned32) == 12345.0f);
  CHECK_HELPER(__floatdidf(conversion64) == -12345.0);
  CHECK_HELPER(__floatdisf(conversion64) == -12345.0f);
  CHECK_HELPER(__floatundidf(conversion_unsigned64) == 12345.0);
  CHECK_HELPER(__floatundisf(conversion_unsigned64) == 12345.0f);
  void __far *destination = (void __far *)copy_destination;
  const void __far *source = (const void __far *)copy_source;
#ifdef __FAR_DATA__
  unsigned data_segment;
  __asm__ volatile("movw %%ds, %0" : "=r"(data_segment));
  CHECK_HELPER(((unsigned long)source >> 16) != data_segment);
#endif
  __asm__ volatile("std" ::: "cc");
  void __far *result = __far_memcpy(destination, source, sizeof(copy_source));
  __asm__ volatile("cld" ::: "cc");
  CHECK_HELPER(result == destination);
  for (unsigned i = 0; i < sizeof(copy_source); ++i)
    CHECK_HELPER(copy_destination[i] == copy_source[i]);
  copy_destination[7] = 'Q';
  __asm__ volatile("std" ::: "cc");
  result = __far_memcpy(destination, source, 0);
  __asm__ volatile("cld" ::: "cc");
  CHECK_HELPER(result == destination);
  CHECK_HELPER(copy_destination[7] == 'Q');
  return okay;
}

int main(int argc, char **argv, char **envp) {
  static const char pass[] = "PASS installed 276\n";
  static const char fail[] = "FAIL installed 276\n";
  int okay = check_helpers();
  CHECK_HELPER(argc == 1);
  CHECK_HELPER(argv && argv[0] && argv[1] == 0);
  CHECK_HELPER(envp != 0);
  CHECK_HELPER(tls == 23);
  CHECK_HELPER(zero_tls == 0);
  tls += 19;
  zero_tls = tls;
  CHECK_HELPER(tls == 42 && zero_tls == 42);
  okay = okay && initialized == 42 && callback(39) == 42 &&
             numerator / denominator == 0x11223344ULL && value * 2.0 == 3.0;
  (void)write(1, okay ? pass : fail, okay ? sizeof(pass) - 1 : sizeof(fail) - 1);
  return okay ? 0 : 23;
}
