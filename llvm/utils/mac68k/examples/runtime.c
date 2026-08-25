#include <MacTraps.h>
#include <assert.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

static int initialized_data = 7;
static int zero_initialized_data;
static int *pointer_to_data = &initialized_data;
static volatile UInt32 numerator = 21;
static volatile UInt32 denominator = 3;
static volatile uint64_t wide_numerator = UINT64_C(0xfedcba9876543210);
static volatile uint64_t wide_denominator = UINT64_C(0x100000001);
static volatile int64_t signed_numerator = -INT64_C(123456789012345);
static volatile int64_t signed_denominator = INT64_C(1000003);
static UInt8 scratch[8];
static int constructor_ran;
static UInt32 quotient;
static uint64_t wide_quotient;
static uint64_t wide_remainder;
static uint64_t wide_rebuilt;
static int64_t signed_quotient;
static int64_t signed_remainder;
static int64_t signed_rebuilt;

static void before_main(void) __attribute__((constructor));
static void before_main(void) {
  uint64_t unsigned_left = wide_numerator;
  uint64_t unsigned_right = wide_denominator;
  int64_t signed_left = signed_numerator;
  int64_t signed_right = signed_denominator;

  constructor_ran = *pointer_to_data;
  zero_initialized_data = 5;
  quotient = numerator / denominator;
  wide_quotient = unsigned_left / unsigned_right;
  wide_remainder = unsigned_left % unsigned_right;
  wide_rebuilt = wide_quotient * unsigned_right + wide_remainder;
  signed_quotient = signed_left / signed_right;
  signed_remainder = signed_left % signed_right;
  signed_rebuilt = signed_quotient * signed_right + signed_remainder;
  memset(scratch, 0x5A, sizeof(scratch));
}

static void after_main(void) { scratch[1] = 0xA5; }

int main(void) {
  int ready = constructor_ran == 7 && initialized_data == 7 &&
              zero_initialized_data == 5 && quotient == 7 &&
              scratch[0] == 0x5A && wide_rebuilt == wide_numerator &&
              signed_rebuilt == signed_numerator;

  assert(ready);
  if (atexit(after_main) != 0)
    return EXIT_FAILURE;
  SysBeep(30);
  return EXIT_SUCCESS;
}
