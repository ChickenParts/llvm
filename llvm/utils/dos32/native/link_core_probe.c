// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <dos32/filesystem.h>
#include <errno.h>
#include <fcntl.h>
#include <fenv.h>
#include <math.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>
#include <wchar.h>
__attribute__((noinline)) static int checked_frame(const char *input) {
  volatile char bytes[32];
  bytes[0] = input[0];
  bytes[31] = input[1];
  return bytes[0] + bytes[31];
}

static int check_decimal(const char *text, uint64_t expected) {
  char *end;
  double value = strtod(text, &end);
  uint64_t bits;
  memcpy(&bits, &value, sizeof(bits));
  return bits == expected && *end == '\0';
}

static int check_decimal_rounding(void) {
  if (fesetround(FE_TONEAREST) ||
      !check_decimal("2.5", UINT64_C(0x4004000000000000)) ||
      !check_decimal("0.1", UINT64_C(0x3fb999999999999a)))
    return 0;
  if (fesetround(FE_DOWNWARD) ||
      !check_decimal("0.1", UINT64_C(0x3fb9999999999999)) ||
      !check_decimal("-0.1", UINT64_C(0xbfb999999999999a)))
    return 0;
  if (fesetround(FE_UPWARD) ||
      !check_decimal("0.1", UINT64_C(0x3fb999999999999a)) ||
      !check_decimal("-0.1", UINT64_C(0xbfb9999999999999)))
    return 0;
  return fesetround(FE_TOWARDZERO) == 0 &&
         check_decimal("0.1", UINT64_C(0x3fb9999999999999)) &&
         check_decimal("-0.1", UINT64_C(0xbfb9999999999999)) &&
         fesetround(FE_TONEAREST) == 0;
}

__attribute__((format(printf, 2, 3)))
static int format_v(char *dst, const char *format, ...) {
  va_list ap;
  va_start(ap, format);
  int count = vsprintf(dst, format, ap);
  va_end(ap);
  return count;
}

static int check_stat_modes(void) {
  const char *path = "MODE.TMP";
  int fd = open(path, O_CREAT | O_TRUNC | O_RDWR, 0666);
  struct stat st;
  if (fd < 0 || fstat(fd, &st) || fchmod(fd, st.st_mode) ||
      fchmod(fd, S_IFREG | 0444) || access(path, W_OK) != -1 ||
      errno != EACCES || fchmod(fd, S_IFREG | 0644) ||
      chmod(path, S_IFREG | 0444) || access(path, W_OK) != -1 ||
      errno != EACCES || chmod(path, S_IFREG | 0644))
    return 0;
  errno = 0;
  if (fchmod(fd, S_IFREG | 04755) != -1 || errno != ENOTSUP ||
      access(path, W_OK))
    return 0;
  errno = 0;
  if (chmod(path, S_IFREG | 01755) != -1 || errno != ENOTSUP ||
      access(path, W_OK))
    return 0;
  return close(fd) == 0 && unlink(path) == 0;
}


static int check_drive_cwd(void) {
  char original[260], original_b[260], queried[260];
  if (!getcwd(original, sizeof(original)) || original[0] != 'A' ||
      !dos32_getdcwd(2, original_b, sizeof(original_b)) ||
      mkdir("B:\\D32CWD", 0777) != 0 || chdir("B:\\D32CWD") != 0 ||
      chdir(original) != 0)
    return 0;
  if (!dos32_getdcwd(2, queried, sizeof(queried)) ||
      strcmp(queried, "B:\\D32CWD") != 0 ||
      !getcwd(queried, sizeof(queried)) || strcmp(queried, original) != 0 ||
      !dos32_getdcwd(0, queried, sizeof(queried)) ||
      strcmp(queried, original) != 0)
    return 0;
  if (dos32_getdcwd(2, queried, 3) != NULL || errno != ERANGE ||
      dos32_getdcwd(27, queried, sizeof(queried)) != NULL || errno != EINVAL ||
      dos32_getdcwd(0, NULL, sizeof(queried)) != NULL || errno != EINVAL)
    return 0;
  return chdir(original_b) == 0 && chdir(original) == 0 &&
         rmdir("B:\\D32CWD") == 0;
}

static int check_realpath(int lfn) {
  char result[260], cwd[260], original_b[260];
  char overlong[261];
  memset(overlong, 'A', sizeof(overlong));
  overlong[260] = '\0';
  errno = 0;
  if (realpath("", result) || errno != ENOENT)
    return 0;
  errno = 0;
  if (realpath(overlong, result) || errno != ENAMETOOLONG)
    return 0;
  errno = 0;
  if (realpath("NUL", result))
    return 0;
  if (!getcwd(cwd, sizeof(cwd)) || !dos32_getdcwd(2, original_b, sizeof(original_b)) ||
      mkdir("RPTEST", 0777) || mkdir("RPTEST/SUB", 0777))
    return 0;
  FILE *f = fopen("RPTEST/SUB/FILE.TXT", "wb");
  if (!f || fputs("x", f) == EOF || fclose(f))
    return 0;
  if (realpath("/RPTEST/SUB/FILE.TXT", result) != result ||
      strcmp(result, "A:/RPTEST/SUB/FILE.TXT"))
    return 0;
  char *allocated = realpath("RPTEST\\SUB\\.\\FILE.TXT", NULL);
  if (!allocated || strcmp(allocated, result))
    return 0;
  free(allocated);
  errno = 0;
  if (realpath("RPTEST/MISSING/../SUB", result) || errno != ENOENT)
    return 0;
  errno = 0;
  if (realpath("RPTEST/SUB/FILE.TXT/../FILE.TXT", result) || errno != ENOTDIR)
    return 0;
  errno = 0;
  if (realpath("RPTEST/SUB/FILE.TXT/", result) || errno != ENOTDIR)
    return 0;
  if (lfn) {
    f = fopen("RPTEST/SUB/DeepName Control.txt", "wb");
    char alias[260];
    if (!f || fclose(f) ||
        !realpath("RPTEST/SUB/DeepName Control.txt", result) ||
        !realpath("RPTEST/SUB/DEEPNA~1.TXT", alias) || strcmp(result, alias) ||
        unlink("RPTEST/SUB/DeepName Control.txt"))
      return 0;
  }
  if (mkdir("B:/RPDIR", 0777) || chdir("B:/RPDIR"))
    return 0;
  f = fopen("DEMO.TXT", "wb");
  if (!f || fclose(f) || chdir(cwd) ||
      realpath("B:.", result) != result || strcmp(result, "B:/RPDIR") ||
      realpath("B:DEMO.TXT", result) != result ||
      strcmp(result, "B:/RPDIR/DEMO.TXT") ||
      !getcwd(result, sizeof(result)) || strcmp(result, cwd) ||
      unlink("B:/RPDIR/DEMO.TXT") || chdir(original_b) || chdir(cwd) ||
      rmdir("B:/RPDIR"))
    return 0;
  return unlink("RPTEST/SUB/FILE.TXT") == 0 && rmdir("RPTEST/SUB") == 0 &&
         rmdir("RPTEST") == 0;
}

static int check_wall_clock(void) {
  struct timespec before, after;
  struct timeval now;
  if (clock_gettime(CLOCK_REALTIME, &before) != 0 ||
      gettimeofday(&now, NULL) != 0 ||
      clock_gettime(CLOCK_REALTIME, &after) != 0 || now.tv_usec < 0 ||
      now.tv_usec >= 1000000)
    return 0;
  return (now.tv_sec > before.tv_sec ||
          (now.tv_sec == before.tv_sec && now.tv_usec >= before.tv_nsec / 1000)) &&
         (now.tv_sec < after.tv_sec ||
          (now.tv_sec == after.tv_sec && now.tv_usec <= after.tv_nsec / 1000));
}

static int check_clearerr(void) {
  const char *path = "CLEARERR.TMP";
  FILE *f = fopen(path, "wb");
  if (!f || fputs("X", f) == EOF || fclose(f))
    return 0;
  f = fopen(path, "rb");
  if (!f || fgetc(f) != 'X' || fgetc(f) != EOF || !feof(f) ||
      fputc('!', f) != EOF || !ferror(f))
    return 0;
  clearerr(f);
  if (feof(f) || ferror(f) || fgetc(f) != EOF || !feof(f) || ferror(f))
    return 0;
  clearerr(f);
  return fseek(f, 0, SEEK_SET) == 0 && fgetc(f) == 'X' && fclose(f) == 0 &&
         remove(path) == 0;
}

int main(int argc, char **argv) {
  wchar_t text[] = L"DOS32";
  if (wcslen(text) != 5 || wcslen(L"") != 0)
    return 1;
  if (trunc(2.75) != 2.0 || trunc(-2.75) != -2.0 || trunc(0.5) != 0.0)
    return 2;
  time_t t = 946684800;
  struct tm utc, local;
  tzset();
  if (!gmtime_r(&t, &utc) || !localtime_r(&t, &local) ||
      utc.tm_year != local.tm_year || utc.tm_mon != local.tm_mon ||
      utc.tm_mday != local.tm_mday || utc.tm_hour != local.tm_hour ||
      utc.tm_min != local.tm_min || utc.tm_sec != local.tm_sec)
    return 3;
  if (checked_frame("AB") != 'A' + 'B')
    return 4;
  if (timezone != 0 || daylight != 0 || !tzname[0] || !tzname[1] ||
      strcmp(tzname[0], "UTC") != 0 || strcmp(tzname[1], "UTC") != 0)
    return 5;
  if (!check_decimal_rounding())
    return 6;
  char text_buffer[32];
  if (sprintf(text_buffer, "id%03d", 42) != 5 ||
      strcmp(text_buffer, "id042") != 0 ||
      format_v(text_buffer, "%s:%.1f", "dos", 2.5) != 7 ||
      strcmp(text_buffer, "dos:2.5") != 0)
    return 7;
  if (sqrtf(6.25f) != 2.5f || floorf(-2.5f) != -3.0f ||
      floorf(2.5f) != 2.0f)
    return 8;
  if (!check_drive_cwd())
    return 9;
  if (!check_wall_clock())
    return 10;
  if (!check_realpath(argc > 1 && strcmp(argv[1], "LFN") == 0))
    return 12;
  if (!check_clearerr())
    return 11;
  if (!check_stat_modes())
    return 12;
  puts("DOS32 LINK CORE PASS");
  return 37;
}
