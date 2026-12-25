// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

// C-locale restartable conversion for the initial static Win95 runtime.
// This profile must remain in the C locale; DBCS and UTF-8 locales require
// a separate locale-aware implementation.
#include <errno.h>
#include <stdio.h>
#include <wchar.h>

int mbsinit(const mbstate_t *state) {
  (void)state;
  return 1;
}

size_t mbrtowc(wchar_t *result, const char *string, size_t count,
               mbstate_t *state) {
  (void)state;
  if (!string)
    return 0;
  if (!count)
    return (size_t)-2;
  unsigned char value = (unsigned char)*string;
  if (value >= 0x80) {
    errno = EILSEQ;
    return (size_t)-1;
  }
  if (result)
    *result = value;
  return value ? 1 : 0;
}

size_t mbrlen(const char *string, size_t count, mbstate_t *state) {
  return mbrtowc(NULL, string, count, state);
}

size_t wcrtomb(char *result, wchar_t character, mbstate_t *state) {
  (void)state;
  if (!result)
    return 1;
  if ((unsigned)character >= 0x80) {
    errno = EILSEQ;
    return (size_t)-1;
  }
  *result = (char)character;
  return 1;
}

wint_t btowc(int character) {
  if (character < 0 || character >= 0x80)
    return WEOF;
  return (wint_t)character;
}

int wctob(wint_t character) {
  return character < 0x80 ? (int)character : EOF;
}

size_t mbsnrtowcs(wchar_t *destination, const char **source, size_t bytes,
                  size_t capacity, mbstate_t *state) {
  const char *cursor = *source;
  size_t count = 0;
  while (bytes && (!destination || count < capacity)) {
    wchar_t character;
    size_t result = mbrtowc(&character, cursor, 1, state);
    if (result == (size_t)-1) {
      if (destination)
        *source = cursor;
      return result;
    }
    if (destination)
      destination[count] = character;
    if (!result) {
      if (destination)
        *source = NULL;
      return count;
    }
    --bytes;
    ++cursor;
    ++count;
  }
  if (destination)
    *source = cursor;
  return count;
}

size_t mbsrtowcs(wchar_t *destination, const char **source, size_t capacity,
                 mbstate_t *state) {
  return mbsnrtowcs(destination, source, (size_t)-1, capacity, state);
}

size_t wcsnrtombs(char *destination, const wchar_t **source, size_t characters,
                  size_t capacity, mbstate_t *state) {
  const wchar_t *cursor = *source;
  size_t count = 0;
  while (characters && (!destination || count < capacity)) {
    char byte;
    if (wcrtomb(&byte, *cursor, state) == (size_t)-1) {
      if (destination)
        *source = cursor;
      return (size_t)-1;
    }
    if (destination)
      destination[count] = byte;
    if (!byte) {
      if (destination)
        *source = NULL;
      return count;
    }
    --characters;
    ++cursor;
    ++count;
  }
  if (destination)
    *source = cursor;
  return count;
}

size_t wcsrtombs(char *destination, const wchar_t **source, size_t capacity,
                 mbstate_t *state) {
  return wcsnrtombs(destination, source, (size_t)-1, capacity, state);
}
