// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <pc.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void serial(const char *text) {
  while (*text) {
    while (!(inportb(0x3fd) & 0x20))
      ;
    outportb(0x3f8, *text++);
  }
}

static void passed(void) { serial("DOS32REF_DONE\r\n"); }

int main(int argc, char **argv) {
  outportb(0x3fb, 0x80);
  outportb(0x3f8, 1);
  outportb(0x3f9, 0);
  outportb(0x3fb, 3);
  outportb(0x3f9, 0);
  outportb(0x3fc, 3);
  serial("DOS32REF_BEGIN\r\n");

  const char *token = getenv("DOS32_TOKEN");
  if (argc != 2 || !argv[0][0] || argv[2] || strcmp(argv[1], "parent") ||
      !token || strcmp(token, "BOOT")) {
    serial("DOS32REF_FAIL: startup arguments or environment\r\n");
    return 1;
  }

  FILE *file = tmpfile();
  if (!file || fputs("DOS32", file) < 0 || fseek(file, 0, SEEK_SET) ||
      fgetc(file) != 'D' || fclose(file)) {
    serial("DOS32REF_FAIL: runtime file round trip\r\n");
    return 1;
  }

  if (atexit(passed)) {
    serial("DOS32REF_FAIL: atexit registration\r\n");
    return 1;
  }
  return 0;
}
