/* Run unchanged with the IA-16 DOS runtime profile in all memory models. */
static volatile int sink;
static volatile int pointed_value = 9;
static volatile int runtime_a = 2;
static volatile int runtime_b = 3;
static volatile unsigned int spill_a = 3;
static volatile unsigned long spill_b = 0x10203UL;
static volatile unsigned int spill_c = 5;
static volatile unsigned int spill_d = 7;
static volatile unsigned int spill_e = 11;

__attribute__((noinline)) static int f(int a, int b) {
  sink = a;
  return b + sink;
}

__attribute__((noinline)) static int g(int a, int b) {
  return f(a + 1, b) + f(b, a);
}

/* AX, DX, BX, CX cannot hold this mixed-width list as one register group.
   The final two words must spill together and be removed by the callee. */
__attribute__((noinline)) static unsigned long spilled_suffix(
    unsigned int a, unsigned long b, unsigned int c, unsigned int d,
    unsigned int e) {
  return a + b + c + d + e;
}

__attribute__((noinline)) static int read_pointed_value(
    const volatile int *value, int increment) {
  return *value + increment;
}

__attribute__((noinline)) static int callback_target(int a, int b) {
  return a + b;
}

typedef int (*binary_function)(int, int);
static binary_function volatile callback = callback_target;
static const volatile int *volatile pointer_input = &pointed_value;

#ifdef IA16_FASTCC_EXTRA_TEST
int ia16_fastcc_extra_test(void);
#endif

/* The DOS startup calls main using C. Other functions in this translation
   unit use the requested WatCall default. */
/* Watcom-compatible external names have a leading underscore, while the DOS
   startup object calls the conventional main symbol. */
__attribute__((cdecl)) int main(void) __asm__("main");
__attribute__((cdecl)) int main(void) {
  int a = runtime_a;
  int b = runtime_b;
  int passed = g(a, b) == 11 && sink == 3 &&
               spilled_suffix(spill_a, spill_b, spill_c, spill_d, spill_e) ==
                   66077UL &&
               read_pointed_value(pointer_input, 4) == 13 &&
               callback(a, b) == 5;
#ifdef IA16_FASTCC_EXTRA_TEST
  passed = passed && ia16_fastcc_extra_test();
#endif
  return passed ? 0 : 1;
}
