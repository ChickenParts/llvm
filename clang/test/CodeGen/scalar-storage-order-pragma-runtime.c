// REQUIRES: native
// RUN: %clang -std=c11 -O2 %s -o %t.native && %t.native
// RUN: %clang -std=c11 -O2 -fsso-struct=big-endian -DDEFAULT_BIG %s -o %t.big && %t.big
// RUN: %clang -std=c11 -O2 -fsso-struct=little-endian -DDEFAULT_LITTLE %s -o %t.little && %t.little

_Static_assert(sizeof(unsigned int) == 4, "test requires 32-bit unsigned int");

struct default_before {
  unsigned int value;
};

#pragma scalar_storage_order little-endian
struct forced_little {
  unsigned int value;
};

#pragma scalar_storage_order big-endian
struct forced_big {
  unsigned int value;
};

#pragma scalar_storage_order default
struct default_after {
  unsigned int value;
};

static struct default_before before = {0x12345678u};
static struct forced_little little = {0x12345678u};
static struct forced_big big = {0x12345678u};
static struct default_after after = {0x12345678u};

static const unsigned char big_pattern[4] = {0x12, 0x34, 0x56, 0x78};
static const unsigned char little_pattern[4] = {0x78, 0x56, 0x34, 0x12};

static int matches(const void *object, const unsigned char *pattern) {
  return __builtin_memcmp(object, pattern, 4) == 0;
}

int main(void) {
  const unsigned char *default_pattern;
#if defined(DEFAULT_BIG)
  default_pattern = big_pattern;
#elif defined(DEFAULT_LITTLE)
  default_pattern = little_pattern;
#elif __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
  default_pattern = little_pattern;
#else
  default_pattern = big_pattern;
#endif

  if (!matches(&before, default_pattern))
    return 1;
  if (!matches(&little, little_pattern))
    return 2;
  if (!matches(&big, big_pattern))
    return 3;
  if (!matches(&after, default_pattern))
    return 4;
  return 0;
}
