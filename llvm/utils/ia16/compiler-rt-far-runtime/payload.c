#include <stdint.h>

#define CORE_CODE __attribute__((section(".text.core.payload"), noinline))
#define SERVICE_CODE __attribute__((section(".text.service.payload"), noinline))
#define FAR_ENTRY                                                            \
  __attribute__((ia16_far, section(".text.service.entry"), noinline))

static volatile uint64_t core_unsigned = 0x8123456789abcdefULL;
static volatile int64_t core_signed = -0x7edcba9876543211LL;
static volatile uint64_t service_unsigned = 0xfedcba9876543210ULL;
static volatile int64_t service_signed = -0x0123456789abcdf0LL;
static volatile uint64_t core_mul_lhs = 0x0123456789abcdefULL;
static volatile uint64_t core_mul_rhs = 0xfedcba9876543211ULL;
static volatile int64_t core_dividend = -0x0123456789abcdefLL;
static volatile int64_t core_divisor = 0x12345LL;
static volatile uint64_t service_divisor = 0x100000001ULL;
static volatile uint16_t shift_counts[] = {0, 1, 31, 32, 63};
volatile uint16_t runtime_bss_probe;

static const uint64_t core_lshr_expected[] = {
    0x8123456789abcdefULL, 0x4091a2b3c4d5e6f7ULL, 0x0000000102468acfULL,
    0x0000000081234567ULL, 0x0000000000000001ULL};
static const uint64_t core_shl_expected[] = {
    0x8123456789abcdefULL, 0x02468acf13579bdeULL, 0xc4d5e6f780000000ULL,
    0x89abcdef00000000ULL, 0x8000000000000000ULL};
static const uint64_t core_ashr_expected[] = {
    0x8123456789abcdefULL, 0xc091a2b3c4d5e6f7ULL, 0xffffffff02468acfULL,
    0xffffffff81234567ULL, 0xffffffffffffffffULL};

static const uint64_t service_lshr_expected[] = {
    0xfedcba9876543210ULL, 0x7f6e5d4c3b2a1908ULL, 0x00000001fdb97530ULL,
    0x00000000fedcba98ULL, 0x0000000000000001ULL};
static const uint64_t service_shl_expected[] = {
    0xfedcba9876543210ULL, 0xfdb97530eca86420ULL, 0x3b2a190800000000ULL,
    0x7654321000000000ULL, 0x0000000000000000ULL};
static const uint64_t service_ashr_expected[] = {
    0xfedcba9876543210ULL, 0xff6e5d4c3b2a1908ULL, 0xfffffffffdb97530ULL,
    0xfffffffffedcba98ULL, 0xffffffffffffffffULL};

static uint16_t SERVICE_CODE service_payload(void) {
  volatile uint16_t stack_canary[3] = {0x1357, 0x2468, 0x369a};
  uint64_t unsigned_value = service_unsigned;
  int64_t signed_value = service_signed;

  if (runtime_bss_probe != 0)
    return 0x51;

  for (uint16_t i = 0; i != 5; ++i) {
    uint16_t count = shift_counts[i];
    if ((unsigned_value >> count) != service_lshr_expected[i])
      return 0x52;
    if ((unsigned_value << count) != service_shl_expected[i])
      return 0x53;
    if ((uint64_t)(signed_value >> count) != service_ashr_expected[i])
      return 0x54;
  }

  if (unsigned_value / service_divisor != 0x00000000fedcba97ULL)
    return 0x55;
  if (unsigned_value % service_divisor != 0x0000000077777779ULL)
    return 0x56;
  if (stack_canary[0] != 0x1357 || stack_canary[1] != 0x2468 ||
      stack_canary[2] != 0x369a)
    return 0x57;

  runtime_bss_probe = 0x5aa5;
  return 0;
}

static uint16_t FAR_ENTRY mz_service_far_entry(void);

uint16_t FAR_ENTRY mz_service_far_entry(void) { return service_payload(); }

uint16_t CORE_CODE mz_core_payload(void) {
  volatile uint16_t stack_canary[3] = {0x7531, 0x8642, 0x9a63};
  uint64_t unsigned_value = core_unsigned;
  int64_t signed_value = core_signed;

  if (runtime_bss_probe != 0)
    return 0x41;

  for (uint16_t i = 0; i != 5; ++i) {
    uint16_t count = shift_counts[i];
    if ((unsigned_value >> count) != core_lshr_expected[i])
      return 0x42;
    if ((unsigned_value << count) != core_shl_expected[i])
      return 0x43;
    if ((uint64_t)(signed_value >> count) != core_ashr_expected[i])
      return 0x44;
  }

  if (core_mul_lhs * core_mul_rhs != 0x235a1df76f0d5adfULL)
    return 0x45;
  if (core_dividend / core_divisor != (int64_t)-0x00000100005b0020LL)
    return 0x46;
  if (core_dividend % core_divisor != -0x654fLL)
    return 0x47;

  if (mz_service_far_entry() != 0)
    return 0x48;
  if (runtime_bss_probe != 0x5aa5)
    return 0x49;
  if (stack_canary[0] != 0x7531 || stack_canary[1] != 0x8642 ||
      stack_canary[2] != 0x9a63)
    return 0x4a;
  return 0;
}
