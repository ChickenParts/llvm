// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <utime.h>
#include <sys/stat.h>
#include <time.h>

static int make_file(const char *name, const char *data) {
  int fd = open(name, O_CREAT | O_EXCL | O_WRONLY, 0666);
  if (fd < 0) return -1;
  int n = (int)strlen(data);
  if (write(fd, data, n) != n) return -1;
  return close(fd);
}
static int contents(const char *name, const char *expected) {
  char data[8] = {0};
  int fd = open(name, O_RDONLY);
  if (fd < 0) return 0;
  int n = read(fd, data, sizeof(data));
  return close(fd) == 0 && n == (int)strlen(expected) && !memcmp(data, expected, n);
}
int main(int argc, char **argv) {
  (void)argv;
  if (make_file("RENA.TXT", "one") || rename("RENA.TXT", "RENB.TXT") ||
      !contents("RENB.TXT", "one")) return 1;
  errno = 0;
  if (rename("ABSENT.TXT", "RENA.TXT") != -1 || errno != ENOENT) return 2;
  if (make_file("RENA.TXT", "two")) return 3;
  if (rename("RENA.TXT", "RENB.TXT") == 0 ||
      !contents("RENA.TXT", "two") || !contents("RENB.TXT", "one")) return 4;
  if (rename("RENA.TXT", "RENA.TXT") ||
      rename("ABSENT.TXT", "ABSENT.TXT") != -1) return 12;
  if (argc > 1) {
    if (make_file("Long file name.txt", "lfn") ||
        rename("Long file name.txt", "Long renamed file.txt") ||
        !contents("Long renamed file.txt", "lfn") ||
        unlink("Long renamed file.txt")) return 13;
  }
  struct utimbuf t = {946684801, 946684801};
  struct stat st;
  if (utime("RENA.TXT", &t) || stat("RENA.TXT", &st) ||
      st.st_mtime != 946684800 || st.st_atime != st.st_mtime ||
      !contents("RENA.TXT", "two")) return 6;
  t.actime += 4;
  errno = 0;
  if (utime("RENA.TXT", &t) != -1 || errno != ENOTSUP ||
      stat("RENA.TXT", &st) || st.st_mtime != 946684800) return 7;
  t.actime = t.modtime = 0;
  errno = 0;
  if (utime("RENA.TXT", &t) != -1 || errno != EOVERFLOW ||
      stat("RENA.TXT", &st) || st.st_mtime != 946684800) return 14;
  if (utime("RENA.TXT", 0) || stat("RENA.TXT", &st)) return 8;
  time_t now = time(0);
  if (st.st_mtime < now - 4 || st.st_mtime > now) return 9;
  errno = 0;
  if (utime("ABSENT.TXT", 0) != -1 || errno != ENOENT) return 10;
  errno = 0;
  if (utime("NUL", 0) != -1 || errno != ENOTSUP) return 11;
  if (make_file("ACCESS.TXT", "date")) return 15;
  t.actime = t.modtime = 946684800;
  if (utime("ACCESS.TXT", &t)) return 16;
  if (unlink("RENA.TXT") || unlink("RENB.TXT")) return 5;
  puts("DOS32 FILE RENAME PASS");
  return 37;
}
