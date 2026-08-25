#include <MacTraps.h>
#include <assert.h>
#include <stdlib.h>
#include <string.h>

static int initialized_data = 7;
static int zero_initialized_data;
static int *pointer_to_data = &initialized_data;
static volatile UInt32 numerator = 21;
static volatile UInt32 denominator = 3;
static UInt8 scratch[8];
static int constructor_ran;
static UInt32 quotient;

static void before_main(void) __attribute__((constructor));
static void before_main(void) {
  constructor_ran = *pointer_to_data;
  zero_initialized_data = 5;
  quotient = numerator / denominator;
  memset(scratch, 0x5A, sizeof(scratch));
}

static void after_main(void) { scratch[1] = 0xA5; }

int main(void) {
  int ready = constructor_ran == 7 && initialized_data == 7 &&
              zero_initialized_data == 5 && quotient == 7 &&
              scratch[0] == 0x5A;

  assert(ready);
  if (atexit(after_main) != 0)
    return EXIT_FAILURE;
  SysBeep(30);
  return EXIT_SUCCESS;
}
