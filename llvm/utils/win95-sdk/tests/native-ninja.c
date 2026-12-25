// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <direct.h>
#include <errno.h>
#include <mm_malloc.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <windows.h>

static_assert(sizeof(struct _stat) == 36, "MSVCRT40 stat ABI size");
static_assert(offsetof(struct _stat, st_size) == 20,
              "MSVCRT40 stat size field");

static int write_file(const char *name, const char *data, const char *mode) {
  FILE *file = fopen(name, mode);
  if (!file)
    return 0;
  int ok = fputs(data, file) != EOF;
  return fclose(file) == 0 && ok;
}

static int contents_equal(const char *name, const char *expected) {
  char buffer[32];
  FILE *file = fopen(name, "rb");
  if (!file)
    return 0;
  size_t count = fread(buffer, 1, sizeof(buffer), file);
  int ok = !ferror(file) && count == strlen(expected) &&
           memcmp(buffer, expected, count) == 0;
  return fclose(file) == 0 && ok;
}

static int run_ninja(void) {
  STARTUPINFOA startup = {0};
  PROCESS_INFORMATION process;
  char command[] = "NINJA.EXE -f BUILD.NIN -j2";
  startup.cb = sizeof(startup);
  if (!CreateProcessA("NINJA.EXE", command, NULL, NULL, TRUE, 0, NULL, NULL,
                      &startup, &process))
    return 0;
  DWORD code = 1;
  int ok = WaitForSingleObject(process.hProcess, INFINITE) == WAIT_OBJECT_0 &&
           GetExitCodeProcess(process.hProcess, &code) && code == 0;
  CloseHandle(process.hThread);
  CloseHandle(process.hProcess);
  return ok;
}

int main(int argc, char **argv) {
  if (argc == 3) {
    // An append makes each action observable even if the same input is rebuilt.
    if (!write_file(argv[1], argv[2], "ab"))
      return 1;
    printf("action %s\n", argv[1]);
    return 0;
  }
  void *small = _mm_malloc(1, 1);
  void *aligned = _mm_malloc(17, 64);
  if (!small || !aligned || (UINT_PTR)aligned % 64)
    return 1;
  _mm_free(small);
  _mm_free(aligned);

  char directory[MAX_PATH];
  DWORD length = GetModuleFileNameA(NULL, directory, sizeof(directory));
  if (!length || length >= sizeof(directory))
    return 2;
  while (length && directory[length - 1] != '\\' &&
         directory[length - 1] != '/')
    --length;
  directory[length] = '\0';
  if (_chdir(directory))
    return 3;
  remove("A.OUT");
  FILE *missing = fopen("A.OUT", "rb");
  if (missing) {
    fclose(missing);
    return 9;
  }
  if (errno != ENOENT)
    return 9;

  remove("B.OUT");
  remove(".ninja_log");
  remove(".ninja_deps");
  if (!write_file("A.IN", "a", "wb") || !write_file("B.IN", "b", "wb") ||
      !write_file("BUILD.NIN",
                  "rule action\n"
                  "  command = SDKHELLO.EXE $out $value\n"
                  "build A.OUT: action A.IN\n"
                  "  value = a\n"
                  "build B.OUT: action B.IN\n"
                  "  value = b\n"
                  "default A.OUT B.OUT\n",
                  "wb"))
    return 4;
  SECURITY_ATTRIBUTES security = {sizeof(security), NULL, TRUE};
  HANDLE nul =
      CreateFileA("NUL", GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE,
                  &security, OPEN_EXISTING, 0, NULL);
  if (nul == INVALID_HANDLE_VALUE || !CloseHandle(nul))
    return 8;
  struct _stat status;
  if (_stat("A.IN", &status) != 0 || status.st_size != 1 ||
      (status.st_mode & _S_IFMT) != _S_IFREG)
    return 10;
  if (!run_ninja() || !contents_equal("A.OUT", "a") ||
      !contents_equal("B.OUT", "b"))
    return 5;
  if (!run_ninja() || !contents_equal("A.OUT", "a") ||
      !contents_equal("B.OUT", "b"))
    return 6;
  // FAT modification time has two-second resolution.
  Sleep(2200);
  if (!write_file("A.IN", "changed", "wb") || !run_ninja() ||
      !contents_equal("A.OUT", "aa") || !contents_equal("B.OUT", "b"))
    return 7;
  printf("WIN95_NATIVE_NINJA_OK 37\n");
  return 37;
}
