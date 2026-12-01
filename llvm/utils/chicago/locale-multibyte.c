//===-- locale-multibyte.c - C locale restartable conversions -------------===//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//===----------------------------------------------------------------------===//
// These functions implement the stateless ASCII C locale only. They must not
// be installed unless non-C locale creation and global locale changes are
// prevented by the embedding runtime. No DBCS or code-page support is implied.
#include <errno.h>
#include <stddef.h>
#include <wchar.h>

size_t chicago_mbrtowc(wchar_t *out, const char *s, size_t n, void *state) {
  (void)state;
  if (!s)
    return 0;
  if (!n)
    return (size_t)-2;
  unsigned char c = (unsigned char)*s;
  if (c >= 0x80) {
    errno = EILSEQ;
    return (size_t)-1;
  }
  if (out)
    *out = (wchar_t)c;
  return c ? 1 : 0;
}
size_t chicago_wcrtomb(char *s, wchar_t c, void *state) {
  (void)state;
  if (!s)
    return 1;
  if ((unsigned long)c >= 0x80) {
    errno = EILSEQ;
    return (size_t)-1;
  }
  *s = (char)c;
  return 1;
}
size_t chicago_mbrlen(const char *s, size_t n, void *state) {
  return chicago_mbrtowc(0, s, n, state);
}
size_t chicago_mbsrtowcs(wchar_t *out, const char **src, size_t n,
                         void *state) {
  const char *s = *src;
  size_t count = 0;
  while (!out || count < n) {
    wchar_t c;
    size_t result = chicago_mbrtowc(&c, s, 1, state);
    if (result == (size_t)-1) {
      if (out)
        *src = s;
      return result;
    }
    if (!result) {
      if (out) {
        out[count] = 0;
        *src = 0;
      }
      return count;
    }
    if (out)
      out[count] = c;
    ++s;
    ++count;
  }
  *src = s;
  return count;
}
int chicago_btowc(int c) { return c >= 0 && c < 128 ? c : 0xffff; }
int chicago_wctob(unsigned short c) { return c < 128 ? c : -1; }
int chicago_wcrtomb_s(size_t *written, char *s, size_t n, wchar_t c,
                      void *state) {
  if (!written)
    return EINVAL;
  *written = 0;
  if (!s) {
    *written = 1;
    return 0;
  }
  if (!n)
    return ERANGE;
  size_t r = chicago_wcrtomb(s, c, state);
  if (r == (size_t)-1) {
    *s = 0;
    return EILSEQ;
  }
  *written = r;
  return 0;
}
#ifdef _WIN32
// MinGW headers mark these functions dllimport; supply the corresponding IAT
// pointers so references in prebuilt libc++ resolve without rebuilding it.
void *_imp__mbrtowc = (void *)chicago_mbrtowc;
void *_imp__mbrlen = (void *)chicago_mbrlen;
void *_imp__mbsrtowcs = (void *)chicago_mbsrtowcs;
void *_imp__wcrtomb = (void *)chicago_wcrtomb;
void *_imp__wcrtomb_s = (void *)chicago_wcrtomb_s;
void *_imp__btowc = (void *)chicago_btowc;
void *_imp__wctob = (void *)chicago_wctob;
#endif
