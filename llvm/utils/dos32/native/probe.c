// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <errno.h>
#include <fcntl.h>
#include <io.h>
#include <math.h>
#include <setjmp.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <strings.h>
#include <sys/select.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

#if ELOOP != 40
#error "DOS32 ELOOP must use its stable POSIX value"
#endif

#if EINPROGRESS != 115
#error "DOS32 EINPROGRESS must use its stable POSIX value"
#endif

extern int __llvm_libc_dos_exec_wait(const char *, const char *);
extern uint64_t __llvm_libc_dos_path_identity(const char *);
extern uint64_t __llvm_libc_dos_get_path_identity(int);
extern int fchmod(int, mode_t);
extern int __llvm_libc_dos_rename(const char *, const char *);
extern int __llvm_libc_dos_set_readonly(const char *, int);
extern int dos32_check_malloc_header(void);
extern int dos32_pipe_poll_probe(void);

enum {
  // Keep the complete parent and child images plus test files within a
  // 1.44 MB boot floppy. The runner independently requires a >1 MB payload,
  // and main checks that the initialized data and stack exceed 1 MB.
  PADDING_SIZE = 0xf0000 + 17,
  OUTPUT_SIZE = 4096 + 97,
  FILE_SIZE = 2 * 4096 + 37,
};

static const struct {
  unsigned char padding[PADDING_SIZE];
  char greeting[sizeof("Hello from LLVM libc on DOS32")];
} image = {
    .padding = {[0] = 0x35, [PADDING_SIZE - 1] = 0x72},
    .greeting = "Hello from LLVM libc on DOS32",
};

// Force a runtime 64-bit division on i386 and read a zero-initialized object.
static volatile uint64_t numerator = 0x100000001ULL;
static volatile uint64_t divisor = 3;
static volatile unsigned zero;

static int equal(const char *left, const char *right) {
  while (*left && *left == *right) {
    ++left;
    ++right;
  }
  return *left == *right;
}

static int check_startup(int argc, char **argv, char **envp) {
  if (argc != 1 && argc != 5)
    return 4;
  if (!argv || !argv[0] || !equal(argv[0], "A:\\DOSRUN.EXE") || argv[argc])
    return 5;
  if (argc == 5 && (!equal(argv[1], "alpha") || !equal(argv[2], "two words") ||
                    !equal(argv[3], "") || !equal(argv[4], "C:\\DATA\\FILE")))
    return 6;
  if (!envp || environ != envp)
    return 7;
  for (char **env = envp; *env; ++env)
    if (equal(*env, argc == 1 ? "LLVM_DOS_TEST=EMPTY" : "LLVM_DOS_TEST=QUOTED"))
      return 0;
  return 7;
}

static unsigned char file_byte(size_t index) {
  return (unsigned char)(index * 29 + index / 257);
}

static int compare_ints(const void *left, const void *right) {
  int a = *(const int *)left;
  int b = *(const int *)right;
  return (a > b) - (a < b);
}

static int check_stdlib_time(void) {
  int values[] = {3, -2, 1, 3, 0};
  qsort(values, sizeof(values) / sizeof(values[0]), sizeof(values[0]),
        compare_ints);
  if (values[0] != -2 || values[1] != 0 || values[2] != 1 || values[3] != 3 ||
      values[4] != 3)
    return 31;
  const int key = 1;
  if (bsearch(&key, values, sizeof(values) / sizeof(values[0]), sizeof(key),
              compare_ints) != &values[2])
    return 36;
  if (strcasecmp("Ruby", "rUBY") != 0 || strcasecmp("a", "B") >= 0)
    return 37;
  if (strncasecmp("ruby!", "RUBY?", 4) != 0 ||
      strncasecmp("ruby", "rubz", 4) >= 0)
    return 38;
  if (atol("-42") != -42L)
    return 39;

  double parsed = atof("8.25");
  int exponent = 0;
  if (parsed != 8.25 || frexp(parsed, &exponent) != 0.515625 || exponent != 4)
    return 34;
  if (dos32_check_malloc_header() != 0)
    return 35;

  time_t timestamp = 946684800;
  struct tm date;
  char buffer[20];
  if (!localtime_r(&timestamp, &date) ||
      strftime(buffer, sizeof(buffer), "%Y-%m-%d %H:%M:%S", &date) != 19 ||
      !equal(buffer, "2000-01-01 00:00:00"))
    return 32;
  return 0;
}

static int check_clock_gettime(void) {
  struct timespec realtime;
  // MS-DOS supports calendar years 1980 through 2099.
  if (clock_gettime(CLOCK_REALTIME, &realtime) != 0 ||
      realtime.tv_sec < 315532800LL || realtime.tv_sec >= 4102444800LL ||
      realtime.tv_nsec < 0 || realtime.tv_nsec >= 1000000000L)
    return 122;

  struct timespec previous = {0, 0};
  for (int i = 0; i < 16; ++i) {
    struct timespec current;
    if (clock_gettime(CLOCK_MONOTONIC, &current) != 0 || current.tv_nsec < 0 ||
        current.tv_nsec >= 1000000000L || current.tv_sec >= realtime.tv_sec ||
        current.tv_sec < previous.tv_sec ||
        (current.tv_sec == previous.tv_sec &&
         current.tv_nsec < previous.tv_nsec))
      return 123;
    previous = current;
  }

  errno = 0;
  if (clock_gettime((clockid_t)-1, &realtime) != -1 || errno != EINVAL)
    return 124;
  return 0;
}

static int check_select(void) {
  fd_set read_set;
  fd_set write_set;
  fd_set error_set;
  FD_ZERO(&read_set);
  FD_SET(1, &read_set);
  if (!FD_ISSET(1, &read_set))
    return 130;
  FD_CLR(1, &read_set);
  if (FD_ISSET(1, &read_set))
    return 131;

  int fd = open("SELECT.BIN", O_RDWR | O_CREAT | O_TRUNC | O_BINARY, 0666);
  if (fd < 0 || write(fd, "sel", 3) != 3 || lseek(fd, 0, SEEK_SET) != 0)
    return 132;

  FD_ZERO(&read_set);
  FD_ZERO(&write_set);
  FD_ZERO(&error_set);
  FD_SET(fd, &read_set);
  FD_SET(fd, &write_set);
  struct timeval zero = {0, 0};
  int ready = select(fd + 1, &read_set, &write_set, &error_set, &zero);
  if (ready != 2 || !FD_ISSET(fd, &read_set) || !FD_ISSET(fd, &write_set) ||
      FD_ISSET(fd, &error_set))
    return 133;

  if (setmode(fd, O_TEXT) != O_BINARY || lseek(fd, 0, SEEK_SET) != 0)
    return 134;
  char contents[3];
  if (read(fd, contents, 1) != 1 || contents[0] != 's')
    return 135;
  int alias = dup(fd);
  if (alias < 0)
    return 136;
  FD_ZERO(&read_set);
  FD_SET(alias, &read_set);
  if (select(alias + 1, &read_set, 0, 0, &zero) != 1 ||
      !FD_ISSET(alias, &read_set) || read(alias, contents + 1, 1) != 1 ||
      contents[1] != 'e' || read(fd, contents + 2, 1) != 1 ||
      contents[2] != 'l' || close(alias) != 0)
    return 137;
  if (read(fd, contents, 1) != 0)
    return 138;
  FD_ZERO(&read_set);
  FD_SET(fd, &read_set);
  if (select(fd + 1, &read_set, 0, 0, &zero) != 1 || !FD_ISSET(fd, &read_set))
    return 139;

  // Ask the headless guest runner for keyboard input over QMP. The first
  // select must observe CON input without consuming it; the next one must see
  // libc's text-mode read-ahead through the duplicate handle.
  int console = open("CON", O_RDONLY | O_TEXT);
  int serial = open("COM1", O_WRONLY | O_BINARY);
  static const char input_request[] = "DOS32NATIVE_SENDKEYS abc.\r\n";
  if (console < 0 || serial < 0 ||
      write(serial, input_request, sizeof(input_request) - 1) !=
          sizeof(input_request) - 1)
    return 140;
  FD_ZERO(&read_set);
  FD_SET(console, &read_set);
  struct timeval input_wait = {5, 0};
  if (select(console + 1, &read_set, 0, 0, &input_wait) != 1 ||
      !FD_ISSET(console, &read_set) || read(console, contents, 1) != 1 ||
      contents[0] != 'a')
    return 141;
  FD_ZERO(&read_set);
  FD_SET(console, &read_set);
  if (select(console + 1, &read_set, 0, 0, &zero) != 1 ||
      !FD_ISSET(console, &read_set) || read(console, contents, 1) != 1 ||
      contents[0] != 'b' || close(console) != 0 || close(serial) != 0)
    return 142;

  // A timed wait with no descriptors must actually wait for its interval.
  struct timeval short_wait = {0, 1};
  struct timespec start;
  struct timespec finish;
  if (clock_gettime(CLOCK_MONOTONIC, &start) != 0 ||
      select(0, 0, 0, 0, &short_wait) != 0 ||
      clock_gettime(CLOCK_MONOTONIC, &finish) != 0 ||
      finish.tv_sec < start.tv_sec ||
      (finish.tv_sec == start.tv_sec && finish.tv_nsec <= start.tv_nsec) ||
      short_wait.tv_sec != 0 || short_wait.tv_usec != 0)
    return 147;

  // Failures must preserve all caller-owned descriptor sets.
  FD_ZERO(&read_set);
  FD_ZERO(&write_set);
  FD_ZERO(&error_set);
  FD_SET(fd, &read_set);
  FD_SET(256, &read_set);
  FD_SET(1, &write_set);
  errno = 0;
  if (select(257, &read_set, &write_set, &error_set, &zero) != -1 ||
      errno != EBADF || !FD_ISSET(fd, &read_set) || !FD_ISSET(256, &read_set) ||
      !FD_ISSET(1, &write_set))
    return 137;

  FD_ZERO(&read_set);
  FD_ZERO(&write_set);
  FD_ZERO(&error_set);
  FD_SET(fd, &error_set);
  FD_SET(256, &error_set);
  errno = 0;
  if (select(257, &read_set, &write_set, &error_set, &zero) != -1 ||
      errno != EBADF || !FD_ISSET(fd, &error_set) || !FD_ISSET(256, &error_set))
    return 143;
  FD_CLR(256, &error_set);
  errno = 0;
  if (select(fd + 1, &read_set, &write_set, &error_set, &zero) != -1 ||
      errno != ENOTSUP || !FD_ISSET(fd, &error_set))
    return 144;

  struct timeval invalid = {0, 1000000};
  FD_ZERO(&read_set);
  FD_SET(fd, &read_set);
  errno = 0;
  if (select(fd + 1, &read_set, 0, 0, &invalid) != -1 || errno != EINVAL ||
      !FD_ISSET(fd, &read_set))
    return 145;

  errno = 0;
  if (select(-1, &read_set, 0, 0, &zero) != -1 || errno != EINVAL ||
      !FD_ISSET(fd, &read_set))
    return 148;
  errno = 0;
  if (select(FD_SETSIZE + 1, &read_set, 0, 0, &zero) != -1 || errno != EINVAL ||
      !FD_ISSET(fd, &read_set))
    return 149;

  if (close(fd) != 0 || unlink("SELECT.BIN") != 0)
    return 146;
  return 0;
}

static int check_setjmp(int value) {
  jmp_buf state;
  switch (setjmp(state)) {
  case 0:
    longjmp(state, value);
  case 1:
    return value != 0;
  case -2:
    return value != -2;
  default:
    return 1;
  }
}

static int check_append(void) {
  const char *path = "APPEND.BIN";
  int fd = open(path, O_WRONLY | O_CREAT, 0666);
  if (fd < 0 || write(fd, "ab", 2) != 2 || close(fd) != 0)
    return 40;

  fd = open(path, O_RDWR | O_CREAT | O_APPEND, 0666);
  if (fd < 0 || lseek(fd, 0, SEEK_SET) != 0 || write(fd, "c", 1) != 1 ||
      lseek(fd, 0, SEEK_CUR) != 3 || lseek(fd, 1, SEEK_SET) != 1 ||
      write(fd, "", 0) != 0 || lseek(fd, 0, SEEK_CUR) != 1 ||
      write(fd, "d", 1) != 1 || lseek(fd, 0, SEEK_CUR) != 4)
    return 41;
  char contents[5] = {};
  if (lseek(fd, 0, SEEK_SET) != 0 || read(fd, contents, 4) != 4 ||
      !equal(contents, "abcd") || close(fd) != 0)
    return 42;

  int reopened = open(path, O_RDWR);
  if (reopened != fd || lseek(reopened, 0, SEEK_SET) != 0 ||
      write(reopened, "z", 1) != 1 || lseek(reopened, 0, SEEK_SET) != 0 ||
      read(reopened, contents, 4) != 4 || !equal(contents, "zbcd") ||
      close(reopened) != 0 || remove(path) != 0)
    return 43;

  fd = open("NUL", O_WRONLY | O_APPEND);
  if (fd < 0 || write(fd, "x", 1) != 1 || close(fd) != 0)
    return 44;
  return 0;
}

static int check_setmode(void) {
  static const unsigned char raw[] = {'A', '\r', '\n', 0x1a, 0, 'B'};
  static const char text[] = {'X', '\n', 'Y'};
  unsigned char contents[sizeof(raw)];
  int fd = open("MODE.BIN", O_CREAT | O_TRUNC | O_RDWR, 0666);
  if (fd < 0) {
    perror("MODE.BIN");
    return 45;
  }
  if (setmode(fd, 0) != -1 || errno != EINVAL ||
      setmode(65535, O_BINARY) != -1 || errno != EBADF ||
      setmode(fd, O_BINARY | O_TEXT) != -1 || errno != EINVAL ||
      setmode(fd, O_BINARY) != O_BINARY || write(fd, raw, sizeof(raw)) !=
                                                sizeof(raw) ||
      setmode(fd, O_TEXT) != O_BINARY || lseek(fd, 0, SEEK_SET) != 0)
    return 46;

  char translated[2];
  if (read(fd, translated, 1) != 1 || translated[0] != 'A' ||
      lseek(fd, 0, SEEK_CUR) != 1 || read(fd, translated, 1) != 1 ||
      translated[0] != '\n' ||
      read(fd, translated, 1) != 0 || setmode(fd, O_BINARY) != O_TEXT ||
      read(fd, contents, sizeof(contents)) != 3 || contents[0] != 0x1a ||
      contents[1] != 0 || contents[2] != 'B' || close(fd) != 0)
    return 47;

  int reopened = open("MODE.BIN", O_RDWR);
  if (reopened != fd || setmode(reopened, O_BINARY) != O_BINARY ||
      lseek(reopened, 0, SEEK_SET) != 0 ||
      read(reopened, contents, sizeof(contents)) != sizeof(raw))
    return 48;
  for (size_t i = 0; i < sizeof(raw); ++i)
    if (contents[i] != raw[i])
      return 49;
  if (close(reopened) != 0 || unlink("MODE.BIN") != 0)
    return 50;

  fd = open("TEXT.BIN", O_CREAT | O_TRUNC | O_RDWR | O_TEXT, 0666);
  if (fd < 0 || setmode(fd, O_BINARY) != O_TEXT ||
      setmode(fd, O_TEXT) != O_BINARY || write(fd, text, sizeof(text)) !=
                                               sizeof(text) ||
      setmode(fd, O_BINARY) != O_TEXT || lseek(fd, 0, SEEK_SET) != 0 ||
      read(fd, contents, 4) != 4 || contents[0] != 'X' ||
      contents[1] != '\r' || contents[2] != '\n' || contents[3] != 'Y' ||
      close(fd) != 0 || unlink("TEXT.BIN") != 0)
    return 51;

  if (open("MODE.BIN", O_CREAT | O_TRUNC | O_BINARY | O_TEXT, 0666) != -1 ||
      errno != EINVAL)
    return 52;
  return 0;
}

static int check_text_read_ahead(void) {
  unsigned char raw[300];
  char translated[400];
  for (size_t i = 0; i < sizeof(raw); ++i)
    raw[i] = 'Q';
  raw[255] = '\r';
  raw[256] = '\n';

  int fd = open("READAHEAD.BIN", O_CREAT | O_TRUNC | O_RDWR | O_BINARY, 0666);
  if (fd < 0 || write(fd, raw, sizeof(raw)) != sizeof(raw) ||
      setmode(fd, O_TEXT) != O_BINARY || lseek(fd, 0, SEEK_SET) != 0 ||
      read(fd, translated, sizeof(translated)) != 299)
    return 55;
  for (size_t i = 0; i < 255; ++i)
    if (translated[i] != 'Q')
      return 56;
  if (translated[255] != '\n')
    return 57;
  for (size_t i = 256; i < 299; ++i)
    if (translated[i] != 'Q')
      return 58;
  if (setmode(fd, O_BINARY) != O_TEXT || lseek(fd, 0, SEEK_SET) != 0 ||
      read(fd, translated, sizeof(raw)) != sizeof(raw))
    return 59;
  for (size_t i = 0; i < sizeof(raw); ++i)
    if ((unsigned char)translated[i] != raw[i])
      return 60;
  if (close(fd) != 0 || unlink("READAHEAD.BIN") != 0)
    return 61;
  return 0;
}

static int check_write_after_read_ahead(void) {
  char contents[sizeof("abcdef") - 1];
  int fd = open("REPOSITION.BIN", O_CREAT | O_TRUNC | O_RDWR, 0666);
  if (fd < 0 || write(fd, "abcdef", sizeof(contents)) != sizeof(contents) ||
      setmode(fd, O_TEXT) != O_BINARY || lseek(fd, 0, SEEK_SET) != 0)
    return 62;
  char first;
  if (read(fd, &first, 1) != 1 || first != 'a' ||
      setmode(fd, O_BINARY) != O_TEXT || write(fd, "Z", 1) != 1 ||
      lseek(fd, 0, SEEK_SET) != 0 ||
      read(fd, contents, sizeof(contents)) != sizeof(contents) ||
      contents[0] != 'a' || contents[1] != 'Z' || contents[2] != 'c' ||
      contents[3] != 'd' || contents[4] != 'e' || contents[5] != 'f')
    return 63;
  if (close(fd) != 0 || unlink("REPOSITION.BIN") != 0)
    return 64;
  return 0;
}

static int check_dup(void) {
  int (*const duplicate)(int) = dup;
  static const unsigned char raw[] = {'A', '\r', '\n', 'B'};
  char byte;
  int fd = open("DUP.BIN", O_CREAT | O_TRUNC | O_RDWR | O_BINARY, 0666);
  if (fd < 0 || write(fd, raw, sizeof(raw)) != sizeof(raw) || close(fd) != 0)
    return 65;

  fd = open("DUP.BIN", O_RDONLY | O_TEXT);
  if (fd < 0 || read(fd, &byte, 1) != 1 || byte != 'A')
    return 66;
  int copy = duplicate(fd);
  uint64_t identity = __llvm_libc_dos_path_identity("DUP.BIN");
  if (copy < 0 || !identity ||
      __llvm_libc_dos_get_path_identity(fd) != identity ||
      __llvm_libc_dos_get_path_identity(copy) != identity)
    return 67;
  if (read(copy, &byte, 1) != 1 || byte != '\n')
    return 68;
  if (lseek(copy, 0, SEEK_SET) != 0 || read(fd, &byte, 1) != 1 || byte != 'A' ||
      close(fd) != 0 || read(copy, &byte, 1) != 1 || byte != '\n')
    return 69;
  if (close(copy) != 0 || duplicate(copy) != -1 || errno != EBADF ||
      duplicate(-1) != -1 || errno != EBADF)
    return 70;

  static const unsigned char mode_raw[] = {'\r', 'X', 'Y'};
  fd = open("DUPMODE.BIN", O_CREAT | O_TRUNC | O_RDWR | O_BINARY, 0666);
  if (fd < 0 || write(fd, mode_raw, sizeof(mode_raw)) != sizeof(mode_raw) ||
      close(fd) != 0)
    return 76;
  fd = open("DUPMODE.BIN", O_RDONLY | O_TEXT);
  if (fd < 0 || read(fd, &byte, 1) != 1 || byte != '\r')
    return 77;
  copy = duplicate(fd);
  if (copy < 0 || setmode(copy, O_BINARY) != O_TEXT ||
      read(copy, &byte, 1) != 1 || byte != 'X' || read(fd, &byte, 1) != 1 ||
      byte != 'Y' || close(copy) != 0 || close(fd) != 0 ||
      unlink("DUPMODE.BIN") != 0)
    return 78;

  static const unsigned char eof_raw[] = {'A', 0x1a, 'B'};
  fd = open("DUPEOF.BIN", O_CREAT | O_TRUNC | O_RDWR | O_BINARY, 0666);
  if (fd < 0 || write(fd, eof_raw, sizeof(eof_raw)) != sizeof(eof_raw) ||
      close(fd) != 0)
    return 79;
  fd = open("DUPEOF.BIN", O_RDONLY | O_TEXT);
  if (fd < 0 || read(fd, &byte, 1) != 1 || byte != 'A' ||
      read(fd, &byte, 1) != 0)
    return 80;
  copy = duplicate(fd);
  if (copy < 0 || lseek(copy, 0, SEEK_SET) != 0 || read(fd, &byte, 1) != 1 ||
      byte != 'A' || close(copy) != 0 || close(fd) != 0 ||
      unlink("DUPEOF.BIN") != 0)
    return 81;

  fd = open("DUPMODE.BIN", O_CREAT | O_TRUNC | O_RDWR | O_BINARY, 0666);
  if (fd < 0 || write(fd, mode_raw, sizeof(mode_raw)) != sizeof(mode_raw) ||
      close(fd) != 0)
    return 82;
  fd = open("DUPMODE.BIN", O_RDONLY | O_TEXT);
  if (fd < 0 || read(fd, &byte, 1) != 1 || byte != '\r')
    return 84;
  copy = duplicate(fd);
  if (copy < 0 || lseek(copy, 0, SEEK_SET) != 0 || read(fd, &byte, 1) != 1 ||
      byte != '\r' || close(copy) != 0 || close(fd) != 0 ||
      unlink("DUPMODE.BIN") != 0)
    return 85;

  static const unsigned char write_raw[] = {'A', '\r', 'X', 'Y'};
  fd = open("DUPWRITE.BIN", O_CREAT | O_TRUNC | O_RDWR | O_BINARY, 0666);
  if (fd < 0 || write(fd, write_raw, sizeof(write_raw)) != sizeof(write_raw) ||
      close(fd) != 0)
    return 86;
  fd = open("DUPWRITE.BIN", O_RDWR | O_TEXT);
  char prefix[2];
  if (fd < 0 || read(fd, prefix, sizeof(prefix)) != sizeof(prefix) ||
      prefix[0] != 'A' || prefix[1] != '\r')
    return 87;
  copy = duplicate(fd);
  if (copy < 0 || lseek(copy, 0, SEEK_CUR) != 2 || write(copy, "Z", 1) != 1 ||
      close(copy) != 0 || close(fd) != 0)
    return 88;
  fd = open("DUPWRITE.BIN", O_RDONLY | O_BINARY);
  unsigned char written[sizeof(write_raw)];
  if (fd < 0 || read(fd, written, sizeof(written)) != sizeof(written) ||
      written[0] != 'A' || written[1] != '\r' || written[2] != 'Z' ||
      written[3] != 'Y' || close(fd) != 0 || unlink("DUPWRITE.BIN") != 0)
    return 89;

  fd = open("DUPWRIT2.BIN", O_CREAT | O_TRUNC | O_RDWR | O_BINARY, 0666);
  if (fd < 0 || write(fd, write_raw, sizeof(write_raw)) != sizeof(write_raw) ||
      close(fd) != 0)
    return 96;
  fd = open("DUPWRIT2.BIN", O_RDWR | O_TEXT);
  if (fd < 0 || read(fd, prefix, sizeof(prefix)) != sizeof(prefix) ||
      prefix[0] != 'A' || prefix[1] != '\r')
    return 97;
  copy = duplicate(fd);
  if (copy < 0 || write(copy, "Z", 1) != 1 || close(copy) != 0 ||
      close(fd) != 0)
    return 98;
  fd = open("DUPWRIT2.BIN", O_RDONLY | O_BINARY);
  if (fd < 0 || read(fd, written, sizeof(written)) != sizeof(written) ||
      written[0] != 'A' || written[1] != '\r' || written[2] != 'Z' ||
      written[3] != 'Y' || close(fd) != 0 || unlink("DUPWRIT2.BIN") != 0)
    return 99;

  static const unsigned char deferred_cr_raw[] = {'A', '\r', '\r'};
  fd = open("DUPCR.BIN", O_CREAT | O_TRUNC | O_RDWR | O_BINARY, 0666);
  if (fd < 0 ||
      write(fd, deferred_cr_raw, sizeof(deferred_cr_raw)) !=
          sizeof(deferred_cr_raw) ||
      close(fd) != 0)
    return 90;
  fd = open("DUPCR.BIN", O_RDONLY | O_TEXT);
  if (fd < 0 || read(fd, prefix, sizeof(prefix)) != 2 || prefix[0] != 'A' ||
      prefix[1] != '\r')
    return 91;
  copy = duplicate(fd);
  if (copy < 0 || setmode(copy, O_BINARY) != O_TEXT ||
      read(copy, &byte, 1) != 1 || byte != '\r' || close(copy) != 0 ||
      close(fd) != 0 || unlink("DUPCR.BIN") != 0)
    return 92;

  static const unsigned char short_cr_raw[] = {'A', '\r'};
  fd = open("DUPCR.BIN", O_CREAT | O_TRUNC | O_RDWR | O_BINARY, 0666);
  if (fd < 0 || write(fd, short_cr_raw, sizeof(short_cr_raw)) !=
                    sizeof(short_cr_raw) ||
      close(fd) != 0)
    return 93;
  fd = open("DUPCR.BIN", O_RDONLY | O_TEXT);
  if (fd < 0 || read(fd, prefix, sizeof(prefix)) != 1 || prefix[0] != 'A')
    return 94;
  copy = duplicate(fd);
  if (copy < 0 || setmode(copy, O_BINARY) != O_TEXT ||
      read(copy, &byte, 1) != 1 || byte != '\r' || close(copy) != 0 ||
      close(fd) != 0 || unlink("DUPCR.BIN") != 0)
    return 95;

  fd = open("DUP.BIN", O_WRONLY | O_APPEND | O_BINARY);
  if (fd < 0)
    return 71;
  copy = duplicate(fd);
  if (copy < 0 || write(copy, "C", 1) != 1 || write(fd, "D", 1) != 1 ||
      close(copy) != 0 || write(fd, "E", 1) != 1 || close(fd) != 0)
    return 72;

  fd = open("DUP.BIN", O_RDONLY | O_BINARY);
  unsigned char contents[sizeof(raw) + 3];
  if (fd < 0 || read(fd, contents, sizeof(contents)) != sizeof(contents))
    return 73;
  for (size_t i = 0; i < sizeof(raw); ++i)
    if (contents[i] != raw[i])
      return 74;
  if (contents[sizeof(raw)] != 'C' || contents[sizeof(raw) + 1] != 'D' ||
      contents[sizeof(raw) + 2] != 'E' || close(fd) != 0 ||
      unlink("DUP.BIN") != 0)
    return 75;
  return 0;
}

static int check_dup2(void) {
  static const unsigned char source_raw[] = {'S', '\r', '\n', 'R'};
  static const unsigned char destination_raw[] = {'D', '\r', '\n', 'X'};
  int fd = open("DUP2SRC.BIN", O_CREAT | O_TRUNC | O_WRONLY | O_BINARY, 0666);
  if (fd < 0 ||
      write(fd, source_raw, sizeof(source_raw)) != sizeof(source_raw) ||
      close(fd) != 0)
    return 101;
  fd = open("DUP2DST.BIN", O_CREAT | O_TRUNC | O_WRONLY | O_BINARY, 0666);
  if (fd < 0 ||
      write(fd, destination_raw, sizeof(destination_raw)) !=
          sizeof(destination_raw) ||
      close(fd) != 0)
    return 102;

  int source = open("DUP2SRC.BIN", O_RDONLY | O_TEXT);
  int destination = open("DUP2DST.BIN", O_RDONLY | O_BINARY);
  if (source < 0 || destination < 0)
    return 103;
  int destination_alias = dup(destination);
  if (destination_alias < 0)
    return 104;
  const uint64_t source_identity = __llvm_libc_dos_get_path_identity(source);
  const uint64_t destination_identity =
      __llvm_libc_dos_get_path_identity(destination);
  if (!source_identity || !destination_identity ||
      source_identity == destination_identity)
    return 105;

  if (dup2(source, destination) != destination ||
      __llvm_libc_dos_get_path_identity(destination) != source_identity ||
      __llvm_libc_dos_get_path_identity(destination_alias) !=
          destination_identity)
    return 106;
  if (dup2(source, source) != source)
    return 107;
  errno = 0;
  if (dup2(0x7fff, 0x7fff) != -1 || errno != EBADF)
    return 108;
  errno = 0;
  if (dup2(0x7fff, destination) != -1 || errno != EBADF ||
      __llvm_libc_dos_get_path_identity(destination) != source_identity)
    return 109;
  // The shared read-ahead buffer can mask a closed DOS handle, so query the
  // destination directly before reading from either duplicate.
  errno = 0;
  if (lseek(destination, 0, SEEK_CUR) != 0)
    return 110;
  errno = 0;
  if (dup2(source, 0x100) != -1 || errno != EBADF)
    return 111;

  char byte;
  if (read(source, &byte, 1) != 1 || byte != 'S' ||
      read(destination, &byte, 1) != 1 || byte != '\n' ||
      read(source, &byte, 1) != 1 || byte != 'R')
    return 112;
  if (read(destination_alias, &byte, 1) != 1 || byte != 'D')
    return 113;
  if (close(source) != 0)
    return 114;
  if (close(destination) != 0)
    return 115;
  if (close(destination_alias) != 0)
    return 116;
  if (unlink("DUP2SRC.BIN") != 0)
    return 117;
  if (unlink("DUP2DST.BIN") != 0)
    return 118;

  fd = open("DUP2APP.BIN", O_CREAT | O_TRUNC | O_WRONLY | O_BINARY, 0666);
  if (fd < 0 || write(fd, "A", 1) != 1 || close(fd) != 0)
    return 119;
  int append_source = open("DUP2APP.BIN", O_WRONLY | O_APPEND | O_BINARY);
  int append_destination =
      open("DUP2DST.BIN", O_CREAT | O_TRUNC | O_WRONLY | O_BINARY, 0666);
  if (append_source < 0 || append_destination < 0 ||
      dup2(append_source, append_destination) != append_destination ||
      write(append_destination, "B", 1) != 1 || close(append_source) != 0 ||
      close(append_destination) != 0)
    return 120;
  fd = open("DUP2APP.BIN", O_RDONLY | O_BINARY);
  char appended[2];
  if (fd < 0 || read(fd, appended, sizeof(appended)) != sizeof(appended) ||
      appended[0] != 'A' || appended[1] != 'B' || close(fd) != 0 ||
      unlink("DUP2APP.BIN") != 0 || unlink("DUP2DST.BIN") != 0)
    return 121;
  return 0;
}

static int check_fchmod(void) {
  int (*const change_mode)(int, mode_t) = fchmod;
  static const char payload[] = "fchmod";
  char contents[sizeof(payload)];
  struct stat status;

  int fd = open("FCHMOD.BIN", O_CREAT | O_TRUNC | O_RDWR | O_BINARY, 0666);
  if (fd < 0 || write(fd, payload, sizeof(payload)) != sizeof(payload))
    return 180;
  int independent = open("FCHMOD.BIN", O_RDONLY | O_BINARY);
  if (independent < 0 || change_mode(fd, 0444) != 0)
    return 180;
  if (stat("FCHMOD.BIN", &status) != 0 || (status.st_mode & 0777) != 0444 ||
      fstat(fd, &status) != 0 || (status.st_mode & 0777) != 0444)
    return 181;

  int denied = open("FCHMOD.BIN", O_WRONLY | O_BINARY);
  if (denied != -1 || errno != EACCES || lseek(fd, 0, SEEK_SET) != 0 ||
      read(fd, contents, sizeof(contents)) != sizeof(contents))
    return 182;
  for (size_t i = 0; i < sizeof(payload); ++i)
    if (contents[i] != payload[i])
      return 183;

  int alias = dup(fd);
  if (alias < 0 || close(fd) != 0 || stat("FCHMOD.BIN", &status) != 0 ||
      (status.st_mode & 0777) != 0444 || close(independent) != 0 ||
      stat("FCHMOD.BIN", &status) != 0 || (status.st_mode & 0777) != 0444 ||
      close(alias) != 0 || stat("FCHMOD.BIN", &status) != 0 ||
      (status.st_mode & 0777) != 0444)
    return 184;
  if (change_mode(alias, 0666) != -1 || errno != EBADF)
    return 185;

  fd = open("FCHMOD.BIN", O_RDONLY | O_BINARY);
  if (fd < 0 || change_mode(fd, 0666) != 0 || close(fd) != 0 ||
      stat("FCHMOD.BIN", &status) != 0 || (status.st_mode & 0777) != 0666)
    return 186;
  denied = open("FCHMOD.BIN", O_WRONLY | O_BINARY);
  if (denied < 0 || close(denied) != 0)
    return 187;

  fd = open("FCHMOD.BIN", O_RDONLY | O_BINARY);
  int target = open("FCHDST.BIN", O_CREAT | O_TRUNC | O_RDWR | O_BINARY, 0666);
  if (fd < 0)
    return 188;
  if (target < 0)
    return 189;
  if (change_mode(fd, 0444) != 0)
    return 190;
  if (dup2(fd, target) != target)
    return 191;
  if (close(fd) != 0)
    return 192;
  if (close(target) != 0)
    return 193;
  if (stat("FCHMOD.BIN", &status) != 0 || (status.st_mode & 0777) != 0444)
    return 194;

  fd = open("FCHMOD.BIN", O_RDONLY | O_BINARY);
  if (fd < 0 || __llvm_libc_dos_rename("FCHMOD.BIN", "FCHMOD2.BIN") != 0 ||
      change_mode(fd, 0666) != 0 || close(fd) != 0 ||
      stat("FCHMOD2.BIN", &status) != 0 || (status.st_mode & 0777) != 0666 ||
      stat("FCHMOD.BIN", &status) != -1 || errno != ENOENT)
    return 195;

  fd = open("FCHMOD2.BIN", O_RDONLY | O_BINARY);
  if (fd < 0 || change_mode(fd, 04777) != -1 || errno != ENOTSUP ||
      close(fd) != 0)
    return 196;

  fd = open("FCHMOD2.BIN", O_RDONLY | O_BINARY);
  if (fd < 0 || change_mode(fd, 0444) != 0)
    return 197;
  if (__llvm_libc_dos_exec_wait("A:\\CHILD.EXE",
                                " \"replace-fchmod\" \"FCHMOD2.BIN\"") != 37)
    return 201;
  if (fstat(fd, &status) != 0 || (status.st_mode & 0777) != 0666)
    return 202;
  if (change_mode(fd, 0666) != -1 || errno != ENOTSUP)
    return 203;
  if (close(fd) != -1 || errno != ENOTSUP ||
      stat("FCHMOD2.BIN", &status) != 0 || (status.st_mode & 0777) != 0666)
    return 204;

  int pipefd[2];
  if (pipe(pipefd) != 0 || change_mode(pipefd[0], 0444) != -1 ||
      errno != ENOTSUP || close(pipefd[0]) != 0 || close(pipefd[1]) != 0)
    return 198;
  if (change_mode(-1, 0444) != -1 || errno != EBADF ||
      change_mode(65535, 0444) != -1 || errno != EBADF)
    return 199;

  if (__llvm_libc_dos_set_readonly("MOVED.BIN", 0) != 0 ||
      remove("MOVED.BIN") != 0 || remove("FCHMOD2.BIN") != 0 ||
      remove("FCHDST.BIN") != 0)
    return 200;
  return 0;
}

static int check_binary_standard_streams(void) {
  static const unsigned char raw[] = {'A', '\r', '\n', 0x1a, 0, 'B'};
  if (write(STDOUT_FILENO, raw, sizeof(raw)) != sizeof(raw))
    return 53;
  int previous = setmode(STDIN_FILENO, O_BINARY);
  if (previous != O_TEXT || setmode(STDIN_FILENO, O_TEXT) != O_BINARY)
    return 53;
  previous = setmode(STDOUT_FILENO, O_BINARY);
  if (previous != O_TEXT || fwrite(raw, 1, sizeof(raw), stdout) != sizeof(raw) ||
      fflush(stdout) != 0 || setmode(STDOUT_FILENO, O_TEXT) != O_BINARY)
    return 54;
  return 0;
}

static int check_file(void) {
  unsigned char *buffer = calloc(4096, 1);
  if (!buffer || (uintptr_t)buffer <= 0x100000)
    return 8;
  for (size_t i = 0; i < 4096; ++i) {
    if (buffer[i] != 0)
      return 8;
    buffer[i] = file_byte(i);
  }
  buffer = realloc(buffer, FILE_SIZE);
  if (!buffer)
    return 9;
  for (size_t i = 0; i < 4096; ++i)
    if (buffer[i] != file_byte(i))
      return 9;
  for (size_t i = 4096; i < FILE_SIZE; ++i)
    buffer[i] = file_byte(i);

  if (open("MISSING.BIN", O_RDONLY) != -1 || errno != ENOENT)
    return 10;
  int file = open("DATA.BIN", O_CREAT | O_EXCL | O_RDWR, 0666);
  if (file < 0 || write(file, buffer, FILE_SIZE) != FILE_SIZE ||
      write(file, buffer, 0) != 0 || close(file) != 0)
    return 11;
  if (open("DATA.BIN", O_CREAT | O_EXCL | O_RDWR, 0666) != -1 ||
      errno != EEXIST)
    return 12;
  file = open("DATA.BIN", O_RDONLY);
  if (file < 0 || lseek(file, -37, SEEK_END) != 8192 ||
      lseek(file, -8192, SEEK_CUR) != 0 || lseek(file, 0, SEEK_SET) != 0)
    return 13;
  if (isatty(file) != 0 || errno != ENOTTY)
    return 25;
  struct stat path_status, link_status, directory_status, handle_status;
  if (stat("DATA.BIN", &path_status) != 0 ||
      !S_ISREG(path_status.st_mode) ||
      path_status.st_size != FILE_SIZE || path_status.st_nlink != 1 ||
      path_status.st_uid != 0 || path_status.st_gid != 0 ||
      path_status.st_blksize != 512 ||
      path_status.st_blocks != (FILE_SIZE + 511) / 512 ||
      path_status.st_mtim.tv_sec <= 0 || path_status.st_mtim.tv_nsec != 0 ||
      path_status.st_atim.tv_sec != path_status.st_mtim.tv_sec ||
      path_status.st_ctim.tv_sec != path_status.st_mtim.tv_sec)
    return 26;
  if (lstat("DATA.BIN", &link_status) != 0 ||
      !S_ISREG(link_status.st_mode) ||
      link_status.st_size != FILE_SIZE)
    return 27;
  if (stat("A:\\", &directory_status) != 0 ||
      !S_ISDIR(directory_status.st_mode) ||
      directory_status.st_size != 0)
    return 28;
  if (stat("MISSING.BIN", &path_status) != -1 || errno != ENOENT ||
      lstat("MISSING.BIN", &path_status) != -1 || errno != ENOENT)
    return 29;
  if (lseek(file, 137, SEEK_SET) != 137 || fstat(file, &handle_status) != 0 ||
      !S_ISREG(handle_status.st_mode) ||
      handle_status.st_size != FILE_SIZE ||
      lseek(file, 0, SEEK_CUR) != 137 || fstat(-1, &handle_status) != -1 ||
      errno != EBADF || fstat(65535, &handle_status) != -1 ||
      errno != EBADF || lseek(file, 0, SEEK_SET) != 0)
    return 30;
  for (size_t i = 0; i < FILE_SIZE; ++i)
    buffer[i] = 0;
  if (read(file, buffer, FILE_SIZE) != FILE_SIZE ||
      read(file, buffer, 1) != 0 || close(file) != 0)
    return 14;
  for (size_t i = 0; i < FILE_SIZE; ++i)
    if (buffer[i] != file_byte(i))
      return 15;
  if (close(file) != -1 || errno != EBADF)
    return 16;
  if (open("MISSING.BIN", O_WRONLY | O_TRUNC) != -1 || errno != ENOENT)
    return 17;
  file = open("TRUNC.BIN", O_WRONLY | O_CREAT, 0666);
  if (file < 0 || write(file, buffer, FILE_SIZE) != FILE_SIZE ||
      close(file) != 0)
    return 18;
  file = open("TRUNC.BIN", O_WRONLY | O_TRUNC);
  if (file < 0 || lseek(file, 0, SEEK_END) != 0 || close(file) != 0)
    return 19;
  if (remove("TRUNC.BIN") != 0 || open("TRUNC.BIN", O_RDONLY) != -1 ||
      errno != ENOENT)
    return 22;
  free(buffer);
  return 0;
}

int main(int argc, char **argv, char **envp) {
  int startup = check_startup(argc, argv, envp);
  if (startup)
    return startup;
  char directory[4];
  if (!getcwd(directory, sizeof(directory)) || !equal(directory, "A:\\") ||
      getcwd(directory, 3) != NULL || errno != ERANGE)
    return 24;
  const char *mode = getenv("LLVM_DOS_TEST");
  if (!mode || !equal(mode, argc == 1 ? "EMPTY" : "QUOTED"))
    return 23;
  int file = check_file();
  if (file)
    return file;
  int append = check_append();
  if (append)
    return append;
  int setmode_status = check_setmode();
  if (setmode_status)
    return setmode_status;
  int read_ahead_status = check_text_read_ahead();
  if (read_ahead_status)
    return read_ahead_status;
  int write_after_read_status = check_write_after_read_ahead();
  if (write_after_read_status)
    return write_after_read_status;
  int dup_status = check_dup();
  if (dup_status)
    return dup_status;
  int dup2_status = check_dup2();
  if (dup2_status)
    return dup2_status;
  int fchmod_status = check_fchmod();
  if (fchmod_status)
    return fchmod_status;
  int stdlib_time = check_stdlib_time();
  if (stdlib_time)
    return stdlib_time;
  int clock_status = check_clock_gettime();
  if (clock_status)
    return clock_status;
  int select_status = check_select();
  if (select_status)
    return select_status;
  int pipe_poll_status = dos32_pipe_poll_probe();
  if (pipe_poll_status) {
    int diagnostic =
        open("PIPEFAIL.TXT", O_CREAT | O_TRUNC | O_WRONLY | O_BINARY, 0600);
    if (diagnostic >= 0) {
      write(diagnostic, &pipe_poll_status, sizeof(pipe_poll_status));
      close(diagnostic);
    }
    return pipe_poll_status;
  }
  if (check_setjmp(0) || check_setjmp(-2))
    return 33;
  int standard_mode = check_binary_standard_streams();
  if (standard_mode)
    return standard_mode;
  if (__llvm_libc_dos_exec_wait("MISSING.EXE", "") != -1 || errno != ENOENT)
    return 20;
  if (__llvm_libc_dos_exec_wait("A:\\CHILD.EXE", " \"child arguments\" \"\"") !=
      37)
    return 21;

  const volatile unsigned char *padding = image.padding;
  char output[OUTPUT_SIZE + 1];
  if ((uintptr_t)image.greeting <= 0x100000 || (uintptr_t)&zero <= 0x100000 ||
      (uintptr_t)output <= 0x100000 || padding[0] != 0x35 ||
      padding[PADDING_SIZE - 1] != 0x72 || zero != 0 ||
      numerator / divisor != 1431655765ULL)
    return 2;

  for (unsigned i = 0; i < OUTPUT_SIZE; ++i)
    output[i] = 'A' + i % 26;
  output[OUTPUT_SIZE] = '\0';
  if (!stdin || !stdout || !stderr || program_invocation_name != argv[0] ||
      !equal(program_invocation_short_name, "DOSRUN.EXE") ||
      puts(image.greeting) < 0 || puts(output) < 0)
    return 3;
  return 37;
}
