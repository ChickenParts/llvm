// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <errno.h>
#include <limits.h>
#include <locale.h>
#include <string.h>

static char c_locale[] = "C";
static char decimal[] = ".";
static char empty[] = "";
static struct lconv conventions = {
  .decimal_point = decimal, .thousands_sep = empty, .grouping = empty,
  .int_curr_symbol = empty, .currency_symbol = empty, .mon_decimal_point = empty,
  .mon_thousands_sep = empty, .mon_grouping = empty,
  .positive_sign = empty, .negative_sign = empty,
  .int_frac_digits = CHAR_MAX, .frac_digits = CHAR_MAX,
  .p_cs_precedes = CHAR_MAX, .p_sep_by_space = CHAR_MAX,
  .n_cs_precedes = CHAR_MAX, .n_sep_by_space = CHAR_MAX,
  .p_sign_posn = CHAR_MAX, .n_sign_posn = CHAR_MAX,
  .int_p_cs_precedes = CHAR_MAX, .int_p_sep_by_space = CHAR_MAX,
  .int_n_cs_precedes = CHAR_MAX, .int_n_sep_by_space = CHAR_MAX,
  .int_p_sign_posn = CHAR_MAX, .int_n_sign_posn = CHAR_MAX
};

static int is_c_locale(const char *name) {
  return !strcmp(name, "C") || !strcmp(name, "POSIX") || !*name;
}

char *setlocale(int category, const char *name) {
  if (category < LC_ALL || category > LC_MESSAGES ||
      (name && !is_c_locale(name)))
    return NULL;
  return c_locale;
}

struct lconv *localeconv(void) { return &conventions; }

locale_t newlocale(int mask, const char *name, locale_t base) {
  if ((mask & ~LC_ALL_MASK) || !name || !is_c_locale(name) ||
      (base && base != (locale_t)c_locale)) {
    errno = EINVAL;
    return NULL;
  }
  return c_locale;
}

void freelocale(locale_t locale) { (void)locale; }
