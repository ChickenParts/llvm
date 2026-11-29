// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <stdio.h>

int main(void) {
  const char *path = "CLEARERR.TMP";
  FILE *f = fopen(path, "wb");
  if (!f || fputs("X", f) == EOF || fclose(f))
    return 1;
  f = fopen(path, "rb");
  if (!f || fgetc(f) != 'X' || fgetc(f) != EOF || !feof(f))
    return 2;
  if (fputc('!', f) != EOF || !ferror(f))
    return 3;
  clearerr(f);
  if (feof(f) || ferror(f)) {
    puts("clearerr failed to reset indicators");
    return 4;
  }
  if (fgetc(f) != EOF || !feof(f) || ferror(f))
    return 5;
  clearerr(f);
  if (fseek(f, 0, SEEK_SET) || fgetc(f) != 'X' || fclose(f) || remove(path))
    return 6;
  puts("DOS32 CLEARERR PASS");
  return 37;
}
