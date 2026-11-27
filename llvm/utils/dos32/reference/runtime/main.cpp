// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <fcntl.h>
#include <pc.h>
#include <process.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

extern "C" void dos32_runtime_serial(const char *Text) {
  while (*Text) {
    while (!(inportb(0x3fd) & 0x20))
      ;
    outportb(0x3f8, *Text++);
  }
}

extern "C" void dos32_runtime_fail(const char *Text) {
  dos32_runtime_serial("DOS32REF_FAIL: ");
  dos32_runtime_serial(Text);
  dos32_runtime_serial("\r\n");
}

static void fail(const char *Text) {
  dos32_runtime_fail(Text);
}

static void complete() { dos32_runtime_serial("DOS32REF_DONE\r\n"); }

static bool check_heap() {
  const size_t SmallBoundary = 65535;
  const size_t LargeBoundary = 65536;
  unsigned char *Small = static_cast<unsigned char *>(malloc(SmallBoundary));
  unsigned char *Blocker = static_cast<unsigned char *>(malloc(257));
  unsigned char *Large = static_cast<unsigned char *>(malloc(LargeBoundary));
  if (!Small || !Blocker || !Large)
    return false;

  if ((reinterpret_cast<uintptr_t>(Small) & 7) ||
      (reinterpret_cast<uintptr_t>(Blocker) & 7) ||
      (reinterpret_cast<uintptr_t>(Large) & 7))
    return false;

  for (size_t Index = 0; Index != SmallBoundary; ++Index)
    Small[Index] = static_cast<unsigned char>(Index ^ 0x5a);
  memset(Blocker, 0xa5, 257);
  memset(Large, 0x3c, LargeBoundary);

  unsigned char *Grown = static_cast<unsigned char *>(
      realloc(Small, LargeBoundary + 1));
  if (!Grown)
    return false;
  for (size_t Index = 0; Index != SmallBoundary; ++Index)
    if (Grown[Index] != static_cast<unsigned char>(Index ^ 0x5a))
      return false;
  if ((reinterpret_cast<uintptr_t>(Grown) & 7) != 0)
    return false;

  const size_t ZeroCount = 0x10001;
  unsigned char *Zeroed = static_cast<unsigned char *>(calloc(ZeroCount, 3));
  if (!Zeroed)
    return false;
  for (size_t Index = 0; Index != ZeroCount * 3; ++Index)
    if (Zeroed[Index] != 0)
      return false;

  free(Zeroed);
  free(Grown);
  free(Blocker);
  free(Large);
  return true;
}

static bool check_binary_file() {
  static const unsigned char Expected[] = {0x00, 0x1a, 0x0d, 0x0a,
                                           0x80, 0xff, 0x5a, 0x7f};
  unsigned char Actual[sizeof(Expected)] = {};
  struct stat Status = {};
  int File = open("RUNTIME.DAT", O_CREAT | O_TRUNC | O_RDWR | O_BINARY,
                  S_IREAD | S_IWRITE);
  if (File < 0)
    return false;

  bool Good = write(File, Expected, sizeof(Expected)) == sizeof(Expected) &&
              lseek(File, 0, SEEK_SET) == 0 &&
              read(File, Actual, sizeof(Actual)) == sizeof(Actual) &&
              memcmp(Expected, Actual, sizeof(Expected)) == 0 &&
              fstat(File, &Status) == 0 && Status.st_size == sizeof(Expected);
  Good = close(File) == 0 && Good;
  if (stat("RUNTIME.DAT", &Status) != 0 ||
      Status.st_size != sizeof(Expected))
    Good = false;
  if (unlink("RUNTIME.DAT") != 0 || access("RUNTIME.DAT", 0) == 0)
    Good = false;
  return Good;
}

static int child(int Argc, char **Argv) {
  const char *Token = getenv("DOS32_CHILD_TOKEN");
  return Argc == 4 && !strcmp(Argv[1], "child") &&
                 !strcmp(Argv[2], "two words") && !strcmp(Argv[3], "tail") &&
                 Token && !strcmp(Token, "inherited")
             ? 37
             : 83;
}

int main(int Argc, char **Argv) {
  if (Argc > 1 && !strcmp(Argv[1], "child"))
    return child(Argc, Argv);

  outportb(0x3fb, 0x80);
  outportb(0x3f8, 1);
  outportb(0x3f9, 0);
  outportb(0x3fb, 3);
  outportb(0x3f9, 0);
  outportb(0x3fc, 3);
  dos32_runtime_serial("DOS32REF_BEGIN\r\n");
  if (atexit(complete) != 0) {
    fail("atexit registration");
    return 1;
  }

  if (Argc != 2 || !Argv[0][0] || Argv[2] || strcmp(Argv[1], "parent")) {
    fail("startup arguments");
    return 1;
  }
  if (!check_heap()) {
    fail("heap alignment, calloc, realloc, or 64KB boundary");
    return 1;
  }
  if (!check_binary_file()) {
    fail("binary file create, read, write, seek, stat, or unlink");
    return 1;
  }
  if (setenv("DOS32_CHILD_TOKEN", "inherited", 1) != 0) {
    fail("setenv");
    return 1;
  }
  int ChildStatus = spawnl(P_WAIT, Argv[0], Argv[0], "child", "two words",
                           "tail", static_cast<const char *>(nullptr));
  if (ChildStatus != 37) {
    fail("child argv, inherited environment, or exit status");
    return 1;
  }

  dos32_runtime_serial("DOS32REF_MAIN_DONE\r\n");
  return 0;
}
