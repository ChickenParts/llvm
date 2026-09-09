/* Host-side differential test for the target-independent word algorithms. */
#include <limits.h>
#include <stdint.h>

long long __muldi3(long long, long long);
unsigned long long __udivmoddi4(unsigned long long, unsigned long long,
                                unsigned long long *);
unsigned long long __udivdi3(unsigned long long, unsigned long long);
unsigned long long __umoddi3(unsigned long long, unsigned long long);
long long __divdi3(long long, long long);
long long __moddi3(long long, long long);
long long __negdi2(long long);
long long __ashldi3(long long, int);
unsigned long long __lshrdi3(unsigned long long, int);
long long __ashrdi3(long long, int);
int __ucmpdi2(unsigned long long, unsigned long long);
int __cmpdi2(long long, long long);

static uint64_t next_random(uint64_t *state) {
  uint64_t value = *state;
  value ^= value << 13;
  value ^= value >> 7;
  value ^= value << 17;
  *state = value;
  return value;
}

static int signed_compare(int64_t left, int64_t right) {
  return left < right ? 0 : left > right ? 2 : 1;
}

static int unsigned_compare(uint64_t left, uint64_t right) {
  return left < right ? 0 : left > right ? 2 : 1;
}

static int check_pair(uint64_t left, uint64_t right) {
  uint64_t divisor = right | UINT64_C(1);
  unsigned long long remainder;
  int64_t signed_left = (int64_t)left;
  int64_t signed_divisor = (int64_t)divisor;
  unsigned int shift = (unsigned int)(right & UINT64_C(63));

  if ((uint64_t)__muldi3((int64_t)left, (int64_t)right) != left * right)
    return 1;
  if (__udivmoddi4(left, divisor, &remainder) != left / divisor ||
      remainder != left % divisor)
    return 2;
  if (__udivdi3(left, divisor) != left / divisor ||
      __umoddi3(left, divisor) != left % divisor)
    return 3;
  if (!(signed_left == INT64_MIN && signed_divisor == -1) &&
      (__divdi3(signed_left, signed_divisor) !=
           signed_left / signed_divisor ||
       __moddi3(signed_left, signed_divisor) !=
           signed_left % signed_divisor))
    return 4;
  if ((uint64_t)__negdi2((int64_t)left) != (uint64_t)(0 - left))
    return 5;
  if ((uint64_t)__ashldi3((int64_t)left, (int)shift) != left << shift)
    return 6;
  if (__lshrdi3(left, (int)shift) != left >> shift)
    return 7;
  if (__ashrdi3(signed_left, (int)shift) != signed_left >> shift)
    return 8;
  if (__ucmpdi2(left, right) != unsigned_compare(left, right))
    return 9;
  if (__cmpdi2(signed_left, (int64_t)right) !=
      signed_compare(signed_left, (int64_t)right))
    return 10;
  return 0;
}

int main(void) {
  static const uint64_t edge_values[] = {
      UINT64_C(0),
      UINT64_C(1),
      UINT64_C(2),
      UINT64_C(3),
      UINT64_C(0x7fffffff),
      UINT64_C(0x80000000),
      UINT64_C(0xffffffff),
      UINT64_C(0x100000000),
      UINT64_C(0x7fffffffffffffff),
      UINT64_C(0x8000000000000000),
      UINT64_C(0xfffffffffffffffe),
      UINT64_C(0xffffffffffffffff),
  };
  uint64_t state = UINT64_C(0x123456789abcdef0);
  unsigned int left_index;
  unsigned int right_index;
  unsigned int iteration;

  for (left_index = 0;
       left_index != sizeof(edge_values) / sizeof(edge_values[0]);
       ++left_index) {
    for (right_index = 0;
         right_index != sizeof(edge_values) / sizeof(edge_values[0]);
         ++right_index) {
      int result = check_pair(edge_values[left_index], edge_values[right_index]);
      if (result != 0)
        return result;
    }
  }

  for (iteration = 0; iteration != 100000u; ++iteration) {
    uint64_t left = next_random(&state);
    uint64_t right = next_random(&state);
    int result = check_pair(left, right);
    if (result != 0)
      return result;
  }

  {
    unsigned long long remainder = 0;
    if (__udivmoddi4(UINT64_C(0x123456789abcdef0), 0, &remainder) !=
            UINT64_MAX ||
        remainder != UINT64_C(0x123456789abcdef0))
      return 11;
  }

  return 0;
}
