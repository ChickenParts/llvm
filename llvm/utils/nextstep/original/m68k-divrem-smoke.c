/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Runtime acceptance for signed M68040 quotient and remainder lowering. */
#include <stdint.h>
#include <stdio.h>

#if defined(__clang__) || defined(__GNUC__)
#define DIVREM_NOINLINE __attribute__((noinline, used, visibility("default")))
#else
#define DIVREM_NOINLINE
#endif

struct divrem_vector {
	int32_t dividend;
	int32_t divisor;
	int32_t quotient;
	int32_t remainder;
	uint32_t live_checksum;
};

/*
 * These expected values are fixed independently of compiler-rt and the
 * candidate operators. Volatile reads keep the operands runtime-selected.
 * The cases include all four sign combinations, non-power-of-two divisors,
 * INT32_MIN with divisors other than -1, and INT32_MAX.
 */
static volatile const struct divrem_vector vectors[] = {
	{ 7, 3, 2, 1, 0x8c848ca1U },
	{ -7, 3, -2, -1, 0x8c848cbbU },
	{ 7, -3, -2, 1, 0x737b736bU },
	{ -7, -3, 2, -1, 0x737b7375U },
	{ (int32_t)0x80000000U, 3, -715827882, -2, 0x0c848cb4U },
	{ (int32_t)0x80000000U, -7, 306783378, -2, 0x0c848caaU },
	{ 2147483647, 7, 306783378, 1, 0xf37b7365U },
	{ 123456789, -97, -1272750, 39, 0x6b4e1683U },
	{ -123456789, 97, -1272750, -39, 0x856877e3U },
	{ -123456789, -97, 1272750, -39, 0x7a978a99U }
};

extern int32_t __divsi3(int32_t, int32_t);
extern int32_t __modsi3(int32_t, int32_t);

/* Keep the compiler-rt oracle calls explicit and observable. */
static int32_t (*volatile oracle_divsi3)(int32_t, int32_t) = __divsi3;
static int32_t (*volatile oracle_modsi3)(int32_t, int32_t) = __modsi3;

DIVREM_NOINLINE int32_t nextstep_m68k_srem_i32(int32_t dividend,
						      int32_t divisor)
{
	volatile int32_t left = dividend;
	volatile int32_t right = divisor;
	return left % right;
}

DIVREM_NOINLINE int32_t nextstep_m68k_sdiv_i32(int32_t dividend,
						      int32_t divisor)
{
	volatile int32_t left = dividend;
	volatile int32_t right = divisor;
	return left / right;
}

DIVREM_NOINLINE void nextstep_m68k_divrem_i32(int32_t dividend,
						 int32_t divisor,
						 int32_t *quotient,
						 int32_t *remainder)
{
	volatile int32_t left = dividend;
	volatile int32_t right = divisor;
	*quotient = left / right;
	*remainder = left % right;
}

/*
 * Pin live values to the data registers across SREM. The empty asm operands
 * keep each value live at both sides of the operation, including D0 and the
 * callee-saved D2-D7 registers. The returned checksum and remainder make
 * clobbers observable to the guest fixture.
 */
DIVREM_NOINLINE uint32_t nextstep_m68k_srem_live_i32(int32_t dividend,
						    int32_t divisor,
						    int32_t *remainder)
{
	volatile int32_t left = dividend;
	volatile int32_t right = divisor;
	register uint32_t live_d0 __asm__("d0") =
		(uint32_t)left ^ 0x13579bdfU;
	register uint32_t live_d1 __asm__("d1") =
		(uint32_t)right ^ 0x2468ace0U;
	register uint32_t live_d2 __asm__("d2") =
		(uint32_t)left + 0x11111111U;
	register uint32_t live_d3 __asm__("d3") =
		(uint32_t)right - 0x22222222U;
	register uint32_t live_d4 __asm__("d4") =
		(uint32_t)left ^ (uint32_t)right;
	register uint32_t live_d5 __asm__("d5") =
		(uint32_t)left + (uint32_t)right;
	register uint32_t live_d6 __asm__("d6") =
		((uint32_t)left * 3U) ^ 0x33333333U;
	register uint32_t live_d7 __asm__("d7") =
		((uint32_t)right * 5U) ^ 0x44444444U;
	int32_t result;

	__asm__ volatile(""
			  : "+r"(live_d0), "+r"(live_d1), "+r"(live_d2),
			    "+r"(live_d3), "+r"(live_d4), "+r"(live_d5),
			    "+r"(live_d6), "+r"(live_d7));
	result = left % right;
	__asm__ volatile(""
			  : "+r"(live_d0), "+r"(live_d1), "+r"(live_d2),
			    "+r"(live_d3), "+r"(live_d4), "+r"(live_d5),
			    "+r"(live_d6), "+r"(live_d7));
	*remainder = result;
	return live_d0 ^ live_d1 ^ live_d2 ^ live_d3 ^ live_d4 ^ live_d5 ^
		live_d6 ^ live_d7;
}

static int checks;
static int failures;

static void check_i32(const char *operation, int vector, int32_t actual,
		      int32_t expected)
{
	++checks;
	if (actual == expected)
		return;
	++failures;
	printf("LLVM-NEXTSTEP-M68K-DIVREM-FAIL vector=%d operation=%s actual=%d expected=%d\n",
	       vector, operation, (int)actual, (int)expected);
}

static void check_u32(const char *operation, int vector, uint32_t actual,
		      uint32_t expected)
{
	++checks;
	if (actual == expected)
		return;
	++failures;
	printf("LLVM-NEXTSTEP-M68K-DIVREM-FAIL vector=%d operation=%s actual=%08x expected=%08x\n",
	       vector, operation, (unsigned int)actual, (unsigned int)expected);
}

int main(void)
{
	unsigned int index;
	const unsigned int vector_count =
		(unsigned int)(sizeof(vectors) / sizeof(vectors[0]));

	for (index = 0; index < vector_count; ++index) {
		int32_t dividend = vectors[index].dividend;
		int32_t divisor = vectors[index].divisor;
		int32_t expected_quotient = vectors[index].quotient;
		int32_t expected_remainder = vectors[index].remainder;
		uint32_t expected_live = vectors[index].live_checksum;
		int32_t oracle_quotient = oracle_divsi3(dividend, divisor);
		int32_t oracle_remainder = oracle_modsi3(dividend, divisor);
		int32_t quotient;
		int32_t remainder;
		int32_t live_remainder;
		uint32_t live_checksum;

		check_i32("srem-known", (int)index,
			  nextstep_m68k_srem_i32(dividend, divisor),
			  expected_remainder);
		check_i32("srem-compiler-rt", (int)index,
			  nextstep_m68k_srem_i32(dividend, divisor),
			  oracle_remainder);
		check_i32("sdiv-known", (int)index,
			  nextstep_m68k_sdiv_i32(dividend, divisor),
			  expected_quotient);
		check_i32("sdiv-compiler-rt", (int)index,
			  nextstep_m68k_sdiv_i32(dividend, divisor),
			  oracle_quotient);

		nextstep_m68k_divrem_i32(dividend, divisor, &quotient, &remainder);
		check_i32("divrem-quotient-known", (int)index, quotient,
			  expected_quotient);
		check_i32("divrem-quotient-compiler-rt", (int)index, quotient,
			  oracle_quotient);
		check_i32("divrem-remainder-known", (int)index, remainder,
			  expected_remainder);
		check_i32("divrem-remainder-compiler-rt", (int)index, remainder,
			  oracle_remainder);

		live_checksum = nextstep_m68k_srem_live_i32(
			dividend, divisor, &live_remainder);
		check_i32("live-srem-known", (int)index, live_remainder,
			  expected_remainder);
		check_i32("live-srem-compiler-rt", (int)index, live_remainder,
			  oracle_remainder);
		check_u32("live-register-checksum", (int)index, live_checksum,
			  expected_live);
	}

	if (failures != 0)
		return 1;
	printf("LLVM-NEXTSTEP-M68K-DIVREM-PASS vectors=%u checks=%d\n",
	       vector_count, checks);
	return 0;
}
