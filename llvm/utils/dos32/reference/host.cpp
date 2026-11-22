// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <pc.h>
#include <process.h>
#include <unistd.h>

static_assert(sizeof(void *) == 4 && sizeof(int) == 4, "DJGPP ILP32");

#ifdef DOS32_MIXED
extern "C" int dos32_call();
#endif
#ifdef DOS32_CXX_EXCEPTION
extern "C" void dos32_throw(int Value, int *Result);
#endif

static void serial(const char *Text) {
  while (*Text) {
    while (!(inportb(0x3fd) & 0x20))
      ;
    outportb(0x3f8, *Text++);
  }
}

int main(int argc, char **argv) {
  if (argc == 2 && std::strcmp(argv[1], "child") == 0)
    return 37;

  outportb(0x3fb, 0x80);
  outportb(0x3f8, 1);
  outportb(0x3f9, 0);
  outportb(0x3fb, 3);
  outportb(0x3f9, 0);
  outportb(0x3fc, 3);
  serial("DOS32REF_BEGIN\r\n");

#ifdef DOS32_MIXED
  if (dos32_call() != 43) {
    serial("DOS32REF_FAIL: mixed COFF call or data relocation\r\n");
    return 1;
  }
#endif

#ifdef DOS32_CXX_EXCEPTION
  int CleanupResult = 0;
  bool Caught = false;
  try {
    dos32_throw(39, &CleanupResult);
  } catch (int Value) {
    Caught = Value == 42;
  }
  if (!Caught || CleanupResult != 7) {
    serial("DOS32REF_FAIL: cross-compiler C++ unwinding\r\n");
    return 1;
  }
#endif

  if (argc != 2 || std::strcmp(argv[1], "parent") || !std::getenv("COMSPEC")) {
    serial("DOS32REF_FAIL: arguments or environment\r\n");
    return 1;
  }

  char Cwd[260];
  if (!getcwd(Cwd, sizeof(Cwd))) {
    serial("DOS32REF_FAIL: getcwd\r\n");
    return 1;
  }
  FILE *File = std::tmpfile();
  if (!File) {
    serial("DOS32REF_FAIL: tmpfile\r\n");
    return 1;
  }
  const bool RoundTrip = std::fputs("llvm", File) >= 0 &&
                         std::fseek(File, 0, SEEK_SET) == 0 &&
                         std::fgetc(File) == 'l';
  const int CloseStatus = std::fclose(File);
  if (!RoundTrip || CloseStatus != 0) {
    serial("DOS32REF_FAIL: file round trip\r\n");
    return 1;
  }

  try {
    throw 42;
  } catch (int Value) {
    if (Value != 42) {
      serial("DOS32REF_FAIL: C++ exception\r\n");
      return 1;
    }
  }

  const int Status = spawnl(P_WAIT, argv[0], argv[0], "child",
                            static_cast<const char *>(nullptr));
  if (Status != 37) {
    serial("DOS32REF_FAIL: child exit status\r\n");
    return 1;
  }
  serial("DOS32REF_DONE\r\n");
  return 0;
}
