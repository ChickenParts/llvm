// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <fcntl.h>
#include <pc.h>
#include <process.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <string>
#include <typeinfo>
#include <unistd.h>

extern "C" {
int dos32_runtime_parent_run = 0;
int dos32_runtime_child_run = 0;
int dos32_runtime_atexit_seen = 0;
int dos32_runtime_constructors_ok();
void dos32_runtime_throw(int *CleanupSeen);
void dos32_runtime_bad_cast();
}

extern "C" void dos32_runtime_serial(const char *Text) {
  static bool Initialized = false;
  if (!Initialized) {
    outportb(0x3fb, 0x80);
    outportb(0x3f8, 1);
    outportb(0x3f9, 0);
    outportb(0x3fb, 3);
    outportb(0x3f9, 0);
    outportb(0x3fc, 3);
    Initialized = true;
  }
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

static void complete() {
  dos32_runtime_atexit_seen = 1;
  dos32_runtime_serial("DOS32REF_ATEXIT\r\n");
}

static bool check_cpp_unwinding() {
  int CleanupSeen = 0;
  bool Caught = false;
  try {
    dos32_runtime_throw(&CleanupSeen);
  } catch (int Value) {
    Caught = Value == 42;
  }
  if (!Caught || CleanupSeen != 1)
    return false;
  dos32_runtime_serial("DOS32REF_THROW_OK\r\n");
  return true;
}

static bool check_cpp_library() {
  try {
    dos32_runtime_bad_cast();
    return false;
  } catch (const std::bad_cast &Error) {
    if (typeid(Error) != typeid(std::bad_cast) || !*Error.what())
      return false;
  }
  const std::string Prefix = "DJGPP compatibility:";
  const std::string Result = Prefix + " libstdc++ on DOS";
  return Result == "DJGPP compatibility: libstdc++ on DOS" &&
         Result.substr(Prefix.size()) == " libstdc++ on DOS";
}

static bool check_builtins() {
  // The variable 64-bit divisor requires the i386 runtime division helper.
  volatile uint64_t Divisor = UINT64_C(0x100000003);
  return UINT64_C(0x90000001c) / Divisor == 9 &&
         UINT64_C(0x90000001c) % Divisor == 1;
}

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
  if (!dos32_runtime_constructors_ok()) {
    fail("child global constructor order");
    return 83;
  }
  return Argc == 4 && !strcmp(Argv[1], "child") &&
                 !strcmp(Argv[2], "two words") && !strcmp(Argv[3], "tail") &&
                 Token && !strcmp(Token, "inherited")
             ? 37
             : 83;
}

int main(int Argc, char **Argv) {
  if (Argc > 1 && !strcmp(Argv[1], "child")) {
    dos32_runtime_child_run = 1;
    return child(Argc, Argv);
  }

  dos32_runtime_parent_run = 1;
  dos32_runtime_serial("DOS32REF_BEGIN\r\n");
  if (!dos32_runtime_constructors_ok()) {
    fail("parent global constructor order");
    return 1;
  }
  if (atexit(complete) != 0) {
    fail("atexit registration");
    return 1;
  }

  if (Argc != 2 || !Argv[0][0] || Argv[2] || strcmp(Argv[1], "parent")) {
    fail("startup arguments");
    return 1;
  }
  if (!check_cpp_unwinding()) {
    fail("typed exception catch or stack cleanup");
    return 1;
  }
  if (!check_cpp_library()) {
    fail("libstdc++ string, RTTI or bad_cast");
    return 1;
  }
  dos32_runtime_serial("DOS32REF_CPP_OK\r\n");
  if (!check_builtins()) {
    fail("unsigned 64-bit division and remainder");
    return 1;
  }
  dos32_runtime_serial("DOS32REF_BUILTINS_OK\r\n");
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
