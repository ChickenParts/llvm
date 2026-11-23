// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#include "llvm-libc-macros/dos/fcntl-macros.h"
#include "llvm-libc-macros/file-seek-macros.h"
#include "llvm-libc-types/off_t.h"
#include "llvm-libc-types/ssize_t.h"

extern char **environ;
extern int __llvm_libc_dos_exec_wait(const char *, const char *);
extern int open(const char *, int, ...);
extern ssize_t read(int, void *, size_t);
extern ssize_t write(int, const void *, size_t);
extern off_t lseek(int, off_t, int);
extern int close(int);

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
  const char *mode = getenv("LLVM_DOS_TEST");
  if (!mode || !equal(mode, argc == 1 ? "EMPTY" : "QUOTED"))
    return 23;
  int file = check_file();
  if (file)
    return file;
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
