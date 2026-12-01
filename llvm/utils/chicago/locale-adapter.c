//===-- locale-adapter.c - Threadless C locale bindings -------------------===//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//===----------------------------------------------------------------------===//
// Activate this object together with locale-multibyte.c, before the MSVCRT
// import library. It intercepts client setlocale calls, accepts only "C",
// and assumes the CRT starts in C locale and no DLL changes it independently.
// This is a threadless bootstrap contract, not general locale support.
#include <ctype.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>
#include <wctype.h>

static char c_locale[] = "C";
void *chicago_create_locale(int category, const char *name) {
  if (category < 0 || category > 5 || !name || strcmp(name, "C"))
    return NULL;
  return c_locale;
}
void chicago_free_locale(void *locale) { (void)locale; }
char *chicago_setlocale(int category, const char *name) {
  if (category < 0 || category > 5 || (name && strcmp(name, "C")))
    return NULL;
  return c_locale;
}
int chicago_configthreadlocale(int flag) {
  if (flag != 0 && flag != 1 && flag != 2)
    return -1;
  return 2;
}
int chicago_strcoll_l(const char *a, const char *b, void *loc) {
  (void)loc;
  return strcmp(a, b);
}
int chicago_wcscoll_l(const wchar_t *a, const wchar_t *b, void *loc) {
  (void)loc;
  return wcscmp(a, b);
}
size_t chicago_strxfrm_l(char *d, const char *s, size_t n, void *loc) {
  (void)loc;
  size_t len = strlen(s);
  if (n) {
    size_t i = 0;
    while (i < n && i <= len) {
      d[i] = s[i];
      ++i;
    }
  }
  return len;
}
size_t chicago_wcsxfrm_l(wchar_t *d, const wchar_t *s, size_t n, void *loc) {
  (void)loc;
  size_t len = wcslen(s);
  if (n) {
    size_t i = 0;
    while (i < n && i <= len) {
      d[i] = s[i];
      ++i;
    }
  }
  return len;
}
int chicago_toupper_l(int c, void *loc) {
  (void)loc;
  return toupper(c);
}
int chicago_tolower_l(int c, void *loc) {
  (void)loc;
  return tolower(c);
}
#define WCLASS(name)                                                           \
  int chicago_##name##_l(unsigned short c, void *loc) {                        \
    (void)loc;                                                                 \
    return name(c);                                                            \
  }
WCLASS(iswspace)
WCLASS(iswprint) WCLASS(iswcntrl) WCLASS(iswupper) WCLASS(iswlower)
    WCLASS(iswalpha) WCLASS(iswdigit) WCLASS(iswpunct) WCLASS(iswxdigit)
#ifdef _WIN32
        extern double legacy_strtod(const char *, char **) __asm__("_strtod")
            __attribute__((dllimport));
#else
#define legacy_strtod strtod
#endif
double chicago_strtod_l(const char *s, char **end, void *loc) {
  (void)loc;
  return legacy_strtod(s, end);
}
extern size_t chicago_mbrtowc(wchar_t *, const char *, size_t, void *);
int chicago_mbtowc_l(wchar_t *out, const char *s, size_t n, void *loc) {
  (void)loc;
  size_t r = chicago_mbrtowc(out, s, n, NULL);
  return r == (size_t)-1 || r == (size_t)-2 ? -1 : (int)r;
}
int chicago_mb_cur_max(void) { return 1; }
#ifdef _WIN32
extern const unsigned short **__cdecl __p__pctype(void)
    __attribute__((dllimport));
const unsigned short *chicago_pctype(void) { return *__p__pctype(); }
#define IAT(name, function) void *_imp__##name = (void *)function
IAT(__pctype_func, chicago_pctype);
IAT(_create_locale, chicago_create_locale);
IAT(_free_locale, chicago_free_locale);
IAT(setlocale, chicago_setlocale);
IAT(_configthreadlocale, chicago_configthreadlocale);
IAT(_strcoll_l, chicago_strcoll_l);
IAT(_wcscoll_l, chicago_wcscoll_l);
IAT(_strxfrm_l, chicago_strxfrm_l);
IAT(_wcsxfrm_l, chicago_wcsxfrm_l);
IAT(_toupper_l, chicago_toupper_l);
IAT(_tolower_l, chicago_tolower_l);
IAT(_iswspace_l, chicago_iswspace_l);
IAT(_iswprint_l, chicago_iswprint_l);
IAT(_iswcntrl_l, chicago_iswcntrl_l);
IAT(_iswupper_l, chicago_iswupper_l);
IAT(_iswlower_l, chicago_iswlower_l);
IAT(_iswalpha_l, chicago_iswalpha_l);
IAT(_iswdigit_l, chicago_iswdigit_l);
IAT(_iswpunct_l, chicago_iswpunct_l);
IAT(_iswxdigit_l, chicago_iswxdigit_l);
IAT(_strtod_l, chicago_strtod_l);
IAT(_mbtowc_l, chicago_mbtowc_l);
IAT(___mb_cur_max_func, chicago_mb_cur_max);
#endif
