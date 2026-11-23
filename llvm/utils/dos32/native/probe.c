// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <stdint.h>

extern int puts(const char *);

enum {
  PADDING_SIZE = 0x100000 + 17,
  OUTPUT_SIZE = 4096 + 97,
};

static const struct {
  unsigned char padding[PADDING_SIZE];
  char greeting[sizeof("Hello from LLVM libc on DOS32")];
} image = {
    .padding = {[0] = 0x35, [PADDING_SIZE - 1] = 0x72},
    .greeting = "Hello from LLVM libc on DOS32",
};

// Force a runtime 64-bit division on i386 and read a zero-initialized object.
static volatile uint64_t numerator = 0x100000001ULL;
static volatile uint64_t divisor = 3;
static volatile unsigned zero;

int main(void) {
  const volatile unsigned char *padding = image.padding;
  char output[OUTPUT_SIZE + 1];
  if ((uintptr_t)image.greeting <= 0x100000 || (uintptr_t)&zero <= 0x100000 ||
      (uintptr_t)output <= 0x100000 || padding[0] != 0x35 ||
      padding[PADDING_SIZE - 1] != 0x72 || zero != 0 ||
      numerator / divisor != 1431655765ULL)
    return 2;

  for (unsigned i = 0; i < OUTPUT_SIZE; ++i)
    output[i] = 'A' + i % 26;
  output[OUTPUT_SIZE] = '\0';
  if (puts(image.greeting) < 0 || puts(output) < 0)
    return 3;
  return 37;
}
