// REQUIRES: native
// RUN: %clang -std=gnu89 -fgnu-lvalue-casts -O0 %s -o %t && %t
// RUN: %clang -std=gnu89 -fgnu-lvalue-casts -O2 %s -o %t && %t

static unsigned char bytes[2];
static unsigned char side_effect_bytes[2];
static int side_effect_count;
static int numbers[2];
static long wide_value;

struct BitFields {
  unsigned int before : 3;
  unsigned int value : 5;
  unsigned int after : 4;
};

static int next_index(void) {
  ++side_effect_count;
  return 0;
}

int main(void) {
  int value;
  int *pointer;
  unsigned char *byte_pointer;
  float float_result;
  struct BitFields bits;

  bytes[0] = 250;
  value = (int)bytes[0] += 10;
  if (value != 4 || bytes[0] != 4)
    return 1;

  value = (int)bytes[0]++;
  if (value != 4 || bytes[0] != 5)
    return 2;
  value = ++(int)bytes[0];
  if (value != 6 || bytes[0] != 6)
    return 3;

  pointer = numbers;
  byte_pointer = (unsigned char *)pointer;
  byte_pointer = (unsigned char *)pointer += 1;
  if ((unsigned char *)pointer - (unsigned char *)numbers != 1 ||
      byte_pointer != (unsigned char *)pointer)
    return 4;

  value = (int)side_effect_bytes[next_index()] += 1;
  if (side_effect_count != 1 || value != 1 || side_effect_bytes[0] != 1)
    return 5;

  value = (const int)bytes[0] = 7;
  if (value != 7 || bytes[0] != 7)
    return 6;

  wide_value = 0;
  float_result = (float)(int)wide_value = 16777217L;
  if (wide_value != 16777217L || float_result != 16777216.0f)
    return 7;

  bits.before = 5;
  bits.value = 30;
  bits.after = 9;
  value = (unsigned int)bits.value = 35;
  if (value != 3 || bits.value != 3 || bits.before != 5 || bits.after != 9)
    return 8;
  value = (unsigned char)bits.value += 5;
  if (value != 8 || bits.value != 8 || bits.before != 5 || bits.after != 9)
    return 9;
  value = (unsigned char)bits.value++;
  if (value != 8 || bits.value != 9 || bits.before != 5 || bits.after != 9)
    return 10;
  value = ++(unsigned int)bits.value;
  if (value != 10 || bits.value != 10 || bits.before != 5 || bits.after != 9)
    return 11;
  return 0;
}
