// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <errno.h>
#include <math.h>
#include <setjmp.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

#include "llvm-libc-macros/dos/fcntl-macros.h"

extern int __llvm_libc_dos_exec_wait(const char *, const char *);
extern int dos32_check_malloc_header(void);
extern int open(const char *, int, ...);

enum {
  PADDING_SIZE = 0x100000 + 17,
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
  int stdlib_time = check_stdlib_time();
  if (stdlib_time)
    return stdlib_time;
  if (check_setjmp(0) || check_setjmp(-2))
    return 33;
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
