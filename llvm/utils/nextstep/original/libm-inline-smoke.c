/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Exercise the SDK's direct FABS and FINT inline wrappers. */
#define _NEXT_SOURCE 1
#define INLINE_MATH 1
#include <math.h>

static unsigned int read_fpcr(void)
{
	unsigned int value;
	__asm__ volatile("fmovel fpc,%0" : "=g" (value) : : "memory");
	return value;
}

static void write_fpcr(unsigned int value)
{
	__asm__ volatile("fmovel %0,fpc" : : "g" (value) : "memory");
}

unsigned long next_libm_native_read_fpsr(void)
{
	unsigned long value;
	__asm__ volatile("fmovel fps,%0" : "=g" (value) : : "memory");
	return value;
}

void next_libm_native_clear_fpsr(void)
{
	unsigned long value = 0;
	__asm__ volatile("fmovel %0,fps" : : "g" (value) : "memory");
}

static int is_negative_zero(double value)
{
	union {
		double value;
		unsigned short word[4];
	} bits;

	bits.value = value;
	return bits.word[0] == 0x8000 && bits.word[1] == 0 &&
	       bits.word[2] == 0 && bits.word[3] == 0;
}

int next_libm_inline_smoke(void)
{
	volatile double absolute_input = -1.5;
	volatile double positive_tie = 2.5;
	volatile double negative_tie = -2.5;
	volatile double negative_zero = -0.0;
	unsigned int saved_fpcr = read_fpcr();
	unsigned int fpcr_base = saved_fpcr & ~0x30U;
	int failures = 0;

	if (fabs(absolute_input) != 1.5)
		failures |= 1;

	/* FPCR rounding mode: nearest-even 00, toward zero 01, toward -infinity
	 * 10, toward +infinity 11. Keep precision and all other controls intact. */
	write_fpcr(fpcr_base | 0x00U);
	if (rint(positive_tie) != 2.0 || rint(negative_tie) != -2.0 ||
	    !is_negative_zero(rint(negative_zero)))
		failures |= 2;

	write_fpcr(fpcr_base | 0x10U);
	if (rint(positive_tie) != 2.0 || rint(negative_tie) != -2.0)
		failures |= 4;

	write_fpcr(fpcr_base | 0x20U);
	if (rint(positive_tie) != 2.0 || rint(negative_tie) != -3.0)
		failures |= 8;

	write_fpcr(fpcr_base | 0x30U);
	if (rint(positive_tie) != 3.0 || rint(negative_tie) != -2.0)
		failures |= 16;

	write_fpcr(saved_fpcr);
	return failures;
}
