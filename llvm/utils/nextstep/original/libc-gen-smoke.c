/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Guest checks for selected original libc/gen archive entry points. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <libc.h>

static void *(*volatile gen_qsort)(void *, size_t, size_t,
		int (*)(const void *, const void *)) = qsort;
static int (*volatile gen_strcasecmp)(const char *, const char *) = strcasecmp;
static void (*volatile gen_swab)(char *, char *, int) = swab;
static char *(*volatile gen_initstate)(unsigned int, char *, int) = initstate;
static long (*volatile gen_random)(void) = random;

struct sort_record {
	int key;
	int order;
};

static int compare_records(const void *left_arg, const void *right_arg)
{
	const struct sort_record *left = left_arg;
	const struct sort_record *right = right_arg;

	if (left->key != right->key)
		return left->key < right->key ? -1 : 1;
	return left->order < right->order ? -1 : left->order != right->order;
}

static int checks;
static int failures;

static void check(int condition, int code)
{
	++checks;
	if (!condition) {
		++failures;
		printf("LLVM-NEXTSTEP-LIBC-GEN-SMOKE-FAIL %d\n", code);
	}
}

int main(void)
{
	static const struct sort_record initial[] = {
		{ 5, 0 }, { 1, 1 }, { 3, 2 }, { 9, 3 },
		{ 5, 4 }, { -1, 5 }, { 3, 6 }, { 0, 7 }
	};
	static const struct sort_record expected[] = {
		{ -1, 5 }, { 0, 7 }, { 1, 1 }, { 3, 2 },
		{ 3, 6 }, { 5, 0 }, { 5, 4 }, { 9, 3 }
	};
	static const char swap_input[] = {
		(char)0x10, (char)0x11, (char)0x12, (char)0x13,
		(char)0x14, (char)0x15, (char)0x16, (char)0x17
	};
	static const char swap_expected[] = {
		(char)0x11, (char)0x10, (char)0x13, (char)0x12,
		(char)0x15, (char)0x14
	};
	static const unsigned char short_expected[] = {
		0xa5, 0xa5, 0xa5, 0xa5
	};
	struct sort_record records[sizeof(initial) / sizeof(initial[0])];
	long expected_state[32];
	long tested_state[32];
	char short_state[4];
	char swapped[8];
	char *old_state;
	long expected_random;
	long tested_random;
	unsigned int i;

	memcpy(records, initial, sizeof(initial));
	gen_qsort(records, sizeof(records) / sizeof(records[0]),
		  sizeof(records[0]), compare_records);
	for (i = 0; i < sizeof(records) / sizeof(records[0]); ++i)
		check(records[i].key == expected[i].key &&
		      records[i].order == expected[i].order, 1 + (int)i);

	check(gen_strcasecmp("NeXTSTEP", "nextstep") == 0, 10);
	check(gen_strcasecmp("disk", "shell") < 0, 11);
	check(gen_strcasecmp("shell", "disk") > 0, 12);

	memset(swapped, 0x55, sizeof(swapped));
	gen_swab((char *)swap_input, swapped, 7);
	check(memcmp(swapped, swap_expected, sizeof(swap_expected)) == 0, 13);
	check((unsigned char)swapped[6] == 0x55 &&
	      (unsigned char)swapped[7] == 0x55, 14);

	gen_initstate(1234, (char *)expected_state, sizeof(expected_state));
	expected_random = gen_random();
	gen_initstate(1234, (char *)tested_state, sizeof(tested_state));
	memset(short_state, 0xa5, sizeof(short_state));
	old_state = gen_initstate(5678, short_state, sizeof(short_state));
	tested_random = gen_random();
	check(old_state == (char *)tested_state, 15);
	check(memcmp(short_state, short_expected, sizeof(short_expected)) == 0, 16);
	check(tested_random == expected_random, 17);

	if (failures != 0)
		return 1;
	printf("LLVM-NEXTSTEP-LIBC-GEN-SMOKE-PASS checks=%d\n", checks);
	return 0;
}
