/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Guest checks for selected original libc/ansi archive entry points. */
#include <errno.h>
#include <limits.h>
#include <locale.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static struct lconv *(*volatile ansi_localeconv)(void) = localeconv;
static char *(*volatile ansi_setlocale)(int, const char *) = setlocale;
static size_t (*volatile ansi_strftime)(char *, size_t, const char *,
	const struct tm *) = strftime;
static long (*volatile ansi_strtol)(const char *, char **, int) = strtol;
static char *(*volatile ansi_strstr)(const char *, const char *) = strstr;

static int checks;
static int failures;

static void check(int condition, int code)
{
	++checks;
	if (!condition) {
		++failures;
		printf("LLVM-NEXTSTEP-LIBC-ANSI-SMOKE-FAIL %d\n", code);
	}
}

int main(void)
{
	static const char expected_format[] =
		"Fri|Friday|Feb|February|PM|09|13|01|039|02|04|05|05|5|06|24|2024|UTC|%|?|%";
	struct lconv *conventions;
	struct tm broken_down_time;
	char formatted[sizeof(expected_format)];
	char guarded[sizeof(expected_format)];
	char haystack[] = "ababa";
	char *locale;
	char *end;
	size_t length;
	long number;

	locale = ansi_setlocale(LC_ALL, NULL);
	check(locale != NULL && strcmp(locale, "C") == 0, 1);
	locale = ansi_setlocale(LC_NUMERIC, "");
	check(locale != NULL && locale[0] == '\0', 30);
	locale = ansi_setlocale(LC_TIME, NULL);
	check(locale != NULL && locale[0] == '\0', 31);
	locale = ansi_setlocale(LC_TIME, "C");
	check(locale != NULL && strcmp(locale, "C") == 0, 32);
	locale = ansi_setlocale(LC_ALL, NULL);
	check(locale != NULL && strcmp(locale, "C") == 0, 2);
	check(ansi_setlocale(LC_ALL, "POSIX") == NULL, 3);
	locale = ansi_setlocale(LC_ALL, NULL);
	check(locale != NULL && strcmp(locale, "C") == 0, 4);

	conventions = ansi_localeconv();
	check(conventions != NULL, 5);
	check(conventions != NULL && conventions->decimal_point != NULL &&
	      strcmp(conventions->decimal_point, ".") == 0, 6);
	check(conventions != NULL && conventions->thousands_sep != NULL &&
	      conventions->thousands_sep[0] == '\0', 7);
	check(conventions != NULL && conventions->grouping != NULL &&
	      conventions->grouping[0] == '\0', 12);
	check(conventions != NULL && conventions->int_curr_symbol != NULL &&
	      conventions->int_curr_symbol[0] == '\0', 13);
	check(conventions != NULL && conventions->currency_symbol != NULL &&
	      conventions->currency_symbol[0] == '\0', 14);
	check(conventions != NULL && conventions->mon_decimal_point != NULL &&
	      conventions->mon_decimal_point[0] == '\0', 15);
	check(conventions != NULL && conventions->mon_thousands_sep != NULL &&
	      conventions->mon_thousands_sep[0] == '\0', 16);
	check(conventions != NULL && conventions->mon_grouping != NULL &&
	      conventions->mon_grouping[0] == '\0', 17);
	check(conventions != NULL && conventions->positive_sign != NULL &&
	      conventions->positive_sign[0] == '\0', 18);
	check(conventions != NULL && conventions->negative_sign != NULL &&
	      conventions->negative_sign[0] == '\0', 19);
	check(conventions != NULL && conventions->int_frac_digits == CHAR_MAX &&
	      conventions->frac_digits == CHAR_MAX &&
	      conventions->p_cs_precedes == CHAR_MAX &&
	      conventions->p_sep_by_space == CHAR_MAX &&
	      conventions->n_cs_precedes == CHAR_MAX &&
	      conventions->n_sep_by_space == CHAR_MAX &&
	      conventions->p_sign_posn == CHAR_MAX &&
	      conventions->n_sign_posn == CHAR_MAX, 20);

	memset(&broken_down_time, 0, sizeof(broken_down_time));
	broken_down_time.tm_year = 124;
	broken_down_time.tm_mon = 1;
	broken_down_time.tm_mday = 9;
	broken_down_time.tm_wday = 5;
	broken_down_time.tm_yday = 39;
	broken_down_time.tm_hour = 13;
	broken_down_time.tm_min = 4;
	broken_down_time.tm_sec = 5;
	broken_down_time.tm_zone = "UTC";
	memset(formatted, '#', sizeof(formatted));
	length = ansi_strftime(formatted, sizeof(formatted),
			       "%a|%A|%b|%B|%p|%d|%H|%I|%j|%m|%M|%S|%U|%w|%W|%y|%Y|%Z|%%|%q|%",
			       &broken_down_time);
	check(length == strlen(expected_format), 8);
	check(memcmp(formatted, expected_format, sizeof(expected_format)) == 0, 9);
	memset(guarded, '#', sizeof(guarded));
	length = ansi_strftime(guarded, strlen(expected_format) + 1,
			       "%a|%A|%b|%B|%p|%d|%H|%I|%j|%m|%M|%S|%U|%w|%W|%y|%Y|%Z|%%|%q|%",
			       &broken_down_time);
	check(length == strlen(expected_format) &&
	      guarded[length] == '\0', 21);
	memset(guarded, '#', sizeof(guarded));
	length = ansi_strftime(guarded, strlen(expected_format),
			       "%a|%A|%b|%B|%p|%d|%H|%I|%j|%m|%M|%S|%U|%w|%W|%y|%Y|%Z|%%|%q|%",
			       &broken_down_time);
	check(length == 0 && guarded[strlen(expected_format)] == '#', 22);

	number = ansi_strtol("  -123xyz", &end, 10);
	check(number == -123, 10);
	check(end != NULL && strcmp(end, "xyz") == 0, 11);
	number = ansi_strtol("077xyz", &end, 0);
	check(number == 63 && end != NULL && *end == 'x', 23);
	number = ansi_strtol("x", &end, 10);
	check(number == 0 && end != NULL && end[0] == 'x', 24);
	errno = 0;
	number = ansi_strtol("2147483648", &end, 10);
	check(number == LONG_MAX && errno == ERANGE, 25);
	check(end != NULL && *end == '\0', 26);

	check(ansi_strstr(haystack, "bab") == haystack + 1, 27);
	check(ansi_strstr(haystack, "xyz") == NULL, 28);
	/* Archived strstr.c does not special-case an empty needle. */
	check(ansi_strstr(haystack, "") == NULL, 29);

	if (failures != 0)
		return 1;
	printf("LLVM-NEXTSTEP-LIBC-ANSI-SMOKE-PASS checks=%d\n", checks);
	return 0;
}
