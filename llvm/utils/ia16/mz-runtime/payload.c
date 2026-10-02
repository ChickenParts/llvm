#include <stdint.h>

typedef uint16_t word;
typedef word (*near_function)(word);

static volatile word initialized_word = 0x5a3c;
static const word lookup_table[] = {0x1020, 0x3142, 0x2198, 0x7654};
volatile uint8_t mz_bss_probe[256];

static word bss_word(void) {
  return (word)(((word)mz_bss_probe[1] << 8) | mz_bss_probe[0]);
}

static word expected_function(word value) {
  return (word)((value ^ initialized_word) + lookup_table[2] + bss_word());
}

static word wrong_function(word value) {
  return (word)((value ^ initialized_word) + lookup_table[2] + bss_word() + 1);
}

#ifdef MZ_BAD_POINTER
static word (*volatile selected_function)(word) = wrong_function;
#else
static word (*volatile selected_function)(word) = expected_function;
#endif

#ifdef MZ_FAR_CALL_PROBE
__attribute__((section(".farservice"), noinline))
word mz_near_helper(word value) { return (word)(value + 3); }

[[clang::ia16_far, gnu::section(".farservice"), gnu::noinline]]
word mz_far_service(word value) {
  word (*volatile helper)(word) = mz_near_helper;
  return (word)(helper(value) + 4);
}
#endif

word mz_payload(void) {
#ifdef MZ_FAR_CALL_PROBE
  if (mz_far_service(1) != 8)
    return 0x32;
#endif

  if (initialized_word != 0x5a3c || lookup_table[2] != 0x2198)
    return 0x20;
  if (mz_bss_probe[0] != 0 || mz_bss_probe[255] != 0)
    return 0x21;

  mz_bss_probe[0] = 0x21;
  mz_bss_probe[1] = 0x43;
  return selected_function(0x1357) == 0xae24 ? 0 : 0x31;
}
