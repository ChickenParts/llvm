/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Guest-side checks for the original NeXT libm archive. */
#define _NEXT_SOURCE 1
#include <errno.h>
#include <math.h>
#include <stdio.h>

typedef struct {
	unsigned pad : 24;
	unsigned iop : 1;
	unsigned ovfl : 1;
	unsigned unfl : 1;
	unsigned dz : 1;
	unsigned inex : 1;
	unsigned pad2 : 3;
} next_fpsr_accrued_t;

typedef struct {
	unsigned pad : 19;
	unsigned ovfl : 1;
	unsigned pad2 : 12;
} next_fpsr_current_t;

/* Keep each reference indirect so the executable must resolve the public
 * functions through its explicitly linked libraries. The fixture is compiled
 * without INLINE_MATH, which otherwise hides several archive calls in the
 * SDK header. */
static double (*volatile libm_sqrt)(double) = sqrt;
static double (*volatile libm_sin)(double) = sin;
static double (*volatile libm_cos)(double) = cos;
static double (*volatile libm_tan)(double) = tan;
static double (*volatile libm_asin)(double) = asin;
static double (*volatile libm_acos)(double) = acos;
static double (*volatile libm_atan)(double) = atan;
static double (*volatile libm_exp)(double) = exp;
static double (*volatile libm_log)(double) = log;
static double (*volatile libm_pow)(double, double) = pow;
static double (*volatile libm_floor)(double) = floor;
static double (*volatile libm_ceil)(double) = ceil;
static double (*volatile libm_fmod)(double, double) = fmod;
static double (*volatile libm_hypot)(double, double) = hypot;
static double (*volatile libm_rint)(double) = rint;
static double (*volatile libm_cosh)(double) = cosh;
static double (*volatile libm_sinh)(double) = sinh;
static double (*volatile libm_tanh)(double) = tanh;
static double (*volatile libm_atanh)(double) = atanh;
static double (*volatile libm_expm1)(double) = expm1;
static double (*volatile libm_log1p)(double) = log1p;
static double (*volatile libm_log10)(double) = log10;
static double (*volatile libm_logb)(double) = logb;
static double (*volatile libm_scalb)(double, int) = scalb;
static double (*volatile libm_drem)(double, double) = drem;

int next_libm_inline_smoke(void);

static int failures;
static int checks;

static double make_infinity(void)
{
	union {
		double value;
		unsigned short word[4];
	} bits;

	bits.word[0] = 0x7ff0;
	bits.word[1] = 0;
	bits.word[2] = 0;
	bits.word[3] = 0;
	return bits.value;
}

static double make_nan(void)
{
	union {
		double value;
		unsigned short word[4];
	} bits;

	bits.word[0] = 0x7ff8;
	bits.word[1] = 0;
	bits.word[2] = 0;
	bits.word[3] = 1;
	return bits.value;
}

static double make_negative_zero(void)
{
	union {
		double value;
		unsigned short word[4];
	} bits;

	bits.word[0] = 0x8000;
	bits.word[1] = 0;
	bits.word[2] = 0;
	bits.word[3] = 0;
	return bits.value;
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

static int is_positive_zero(double value)
{
	union {
		double value;
		unsigned short word[4];
	} bits;

	bits.value = value;
	return bits.word[0] == 0 && bits.word[1] == 0 &&
	       bits.word[2] == 0 && bits.word[3] == 0;
}

static int is_nan(double value)
{
	union {
		double value;
		unsigned short word[4];
	} bits;

	bits.value = value;
	return (bits.word[0] & 0x7ff0) == 0x7ff0 &&
	       ((bits.word[0] & 0x000f) != 0 || bits.word[1] != 0 ||
	        bits.word[2] != 0 || bits.word[3] != 0);
}

static int close_to(double value, double expected, double tolerance)
{
	double difference = value - expected;
	if (difference < 0.0)
		difference = -difference;
	return difference <= tolerance;
}

static next_fpsr_accrued_t read_fpsr_accrued(void)
{
	next_fpsr_accrued_t status;
	__asm__ volatile("fmovel fps,%0" : "=g" (status) : : "memory");
	return status;
}

static next_fpsr_current_t read_fpsr_current(void)
{
	next_fpsr_current_t status;
	__asm__ volatile("fmovel fps,%0" : "=g" (status) : : "memory");
	return status;
}

static void clear_fpsr(void)
{
	next_fpsr_accrued_t status;
	status.pad = 0;
	status.iop = 0;
	status.ovfl = 0;
	status.unfl = 0;
	status.dz = 0;
	status.inex = 0;
	status.pad2 = 0;
	__asm__ volatile("fmovel %0,fps" : : "g" (status) : "memory");
}

static void check(int condition, int code)
{
	++checks;
	if (!condition) {
		++failures;
		printf("LLVM-NEXTSTEP-LIBM-SMOKE-FAIL %d\n", code);
	}
}

int main(void)
{
	const double pi = 3.14159265358979323846;
	const double tolerance = 0.000000000001;
	const double infinity = make_infinity();
	const double nan_value = make_nan();
	volatile double overflow_input = 1000.0;
	volatile double underflow_input = -1000.0;
	double value;
	int inline_failures;
	next_fpsr_accrued_t accrued;
	next_fpsr_current_t current;

	check(close_to(libm_sqrt(4.0), 2.0, tolerance), 1);
	check(close_to(libm_sin(pi / 6.0), 0.5, tolerance), 2);
	check(close_to(libm_cos(pi / 3.0), 0.5, tolerance), 3);
	check(close_to(libm_tan(pi / 4.0), 1.0, tolerance), 4);
	check(close_to(libm_asin(0.5), pi / 6.0, tolerance), 5);
	check(close_to(libm_acos(0.5), pi / 3.0, tolerance), 6);
	check(close_to(libm_atan(1.0), pi / 4.0, tolerance), 7);
	check(close_to(libm_exp(1.0), 2.7182818284590452354, tolerance), 8);
	check(close_to(libm_log(2.7182818284590452354), 1.0, tolerance), 9);
	check(close_to(libm_pow(2.0, 10.0), 1024.0, tolerance), 10);
	check(close_to(libm_pow(-2.0, 3.0), -8.0, tolerance), 27);
	check(libm_floor(-1.5) == -2.0, 11);
	check(libm_ceil(-1.5) == -1.0, 12);
	check(close_to(libm_fmod(7.5, 2.0), 1.5, tolerance), 13);
	check(close_to(libm_hypot(3.0, 4.0), 5.0, tolerance), 14);
	check(close_to(libm_cosh(1.0), 1.5430806348152437, tolerance), 54);
	check(close_to(libm_sinh(1.0), 1.1752011936438014, tolerance), 55);
	check(close_to(libm_tanh(1.0), 0.7615941559557649, tolerance), 56);
	check(close_to(libm_atanh(0.5), 0.5493061443340549, tolerance), 57);
	check(close_to(libm_expm1(1.0), 1.7182818284590452, tolerance), 58);
	check(close_to(libm_log1p(1.0), 0.6931471805599453, tolerance), 59);
	check(close_to(libm_log10(10.0), 1.0, tolerance), 60);
	check(libm_logb(8.0) == 3.0, 61);
	check(libm_scalb(1.5, 3) == 12.0, 62);
	check(libm_drem(7.5, 2.0) == -0.5, 63);
	check(libm_rint(2.5) == 2.0, 48);
	check(libm_rint(3.5) == 4.0, 49);
	value = libm_rint(make_negative_zero());
	check(is_positive_zero(value), 83);

	check(libm_sqrt(0.0) == 0.0, 15);
	check(is_negative_zero(libm_sqrt(make_negative_zero())), 16);
	check(is_negative_zero(libm_sin(make_negative_zero())), 17);
	check(libm_cos(make_negative_zero()) == 1.0, 18);
	check(is_negative_zero(libm_tan(make_negative_zero())), 19);
	check(libm_floor(-2.0) == -2.0, 20);
	check(libm_ceil(2.0) == 2.0, 21);
	check(libm_sqrt(infinity) == infinity, 22);
	check(libm_exp(infinity) == infinity, 23);
	check(libm_exp(-infinity) == 0.0, 51);
	check(libm_log(infinity) == infinity, 52);
	check(is_nan(libm_sin(nan_value)), 24);
	value = libm_cos(infinity);
	check(is_nan(value), 25);
	check(libm_log(1.0) == 0.0, 26);
	check(is_negative_zero(libm_fmod(make_negative_zero(), 2.0)), 28);
	check(is_negative_zero(libm_logb(make_negative_zero())), 65);
	/* The NeXT logb wrapper is direct FGETEXP: 040/68881 semantics preserve
	 * signed zero and return NaN+OPERR for infinity rather than IEEE logb's
	 * signed-infinity results. */
	clear_fpsr();
	errno = 0;
	value = libm_logb(infinity);
	accrued = read_fpsr_accrued();
	check(is_nan(value), 66);
	check(accrued.iop != 0, 67);
	check(errno == 0, 68);
	/* The archived IEEE/fmod.c adjustment returns +2.5 for (-5.5, 2.0).
	 * This pins the historical source result; it is not a POSIX fmod claim. */
	check(libm_fmod(-5.5, 2.0) == 2.5, 50);

	errno = 0;
	value = libm_sqrt(-1.0);
	check(is_nan(value), 29);
	check(errno == EDOM, 30);

	errno = 0;
	value = libm_log(-1.0);
	check(is_nan(value), 31);
	check(errno == EDOM, 32);

	errno = 0;
	value = libm_asin(2.0);
	check(is_nan(value), 33);
	check(errno == EDOM, 34);

	errno = 0;
	value = libm_acos(2.0);
	check(is_nan(value), 35);
	check(errno == EDOM, 36);

	errno = 0;
	value = libm_asin(nan_value);
	check(is_nan(value), 86);
	check(errno == EDOM, 87);

	errno = 0;
	value = libm_acos(nan_value);
	check(is_nan(value), 88);
	check(errno == EDOM, 89);

	errno = 0;
	value = libm_fmod(4.0, 0.0);
	check(is_nan(value), 37);
	check(errno == EDOM, 38);

	errno = 0;
	value = libm_pow(-2.0, 0.5);
	check(is_nan(value), 39);
	check(errno == EDOM, 40);

	errno = EDOM;
	check(libm_sqrt(4.0) == 2.0, 41);
	check(errno == EDOM, 42);

	clear_fpsr();
	errno = 0;
	value = libm_exp(overflow_input);
	current = read_fpsr_current();
	accrued = read_fpsr_accrued();
	check(value == infinity, 43);
	check(errno == ERANGE, 44);
	check(current.ovfl != 0, 45);
	check(accrued.ovfl != 0, 53);

	clear_fpsr();
	errno = 0;
	value = libm_exp(underflow_input);
	check(is_positive_zero(value), 84);
	check(errno == 0, 85);

	clear_fpsr();
	errno = 0;
	value = libm_cosh(overflow_input);
	current = read_fpsr_current();
	accrued = read_fpsr_accrued();
	check(value == infinity, 70);
	check(errno == ERANGE, 71);
	check(current.ovfl != 0, 72);
	check(accrued.ovfl != 0, 73);

	clear_fpsr();
	errno = 0;
	value = libm_sinh(overflow_input);
	current = read_fpsr_current();
	accrued = read_fpsr_accrued();
	check(value == infinity, 74);
	check(errno == ERANGE, 75);
	check(current.ovfl != 0, 76);
	check(accrued.ovfl != 0, 77);

	clear_fpsr();
	errno = 0;
	value = libm_sqrt(-1.0);
	accrued = read_fpsr_accrued();
	check(is_nan(value), 46);
	check(accrued.iop != 0, 47);

	inline_failures = next_libm_inline_smoke();
	check((inline_failures & 1) == 0, 78);
	check((inline_failures & 2) == 0, 79);
	check((inline_failures & 4) == 0, 80);
	check((inline_failures & 8) == 0, 81);
	check((inline_failures & 16) == 0, 82);

	if (failures != 0)
		return 1;
	printf("LLVM-NEXTSTEP-LIBM-SMOKE-PASS checks=%d\n", checks);
	return 0;
}
