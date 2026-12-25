// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <direct.h>
#include <stdio.h>
#include <string.h>
#include <windows.h>

static int run(const char *tool, const char *arguments) {
  char path[MAX_PATH], command[1024];
  snprintf(path, sizeof(path), "CMROOT\\BIN\\%s.EXE", tool);
  snprintf(command, sizeof(command), "\"%s\" %s", path, arguments);
  STARTUPINFOA startup = {sizeof(startup)};
  startup.dwFlags = STARTF_USESTDHANDLES;
  startup.hStdInput = GetStdHandle(STD_INPUT_HANDLE);
  startup.hStdOutput = GetStdHandle(STD_OUTPUT_HANDLE);
  startup.hStdError = startup.hStdOutput;
  PROCESS_INFORMATION process;
  if (!CreateProcessA(path, command, NULL, NULL, TRUE, 0, NULL, NULL, &startup,
                      &process)) {
    printf("%s launch failed: %lu\n", tool, GetLastError());
    return 0;
  }
  DWORD code = 1;
  int ok = WaitForSingleObject(process.hProcess, INFINITE) == WAIT_OBJECT_0 &&
           GetExitCodeProcess(process.hProcess, &code) && code == 0;
  CloseHandle(process.hThread);
  CloseHandle(process.hProcess);
  if (!ok)
    printf("%s failed: %lu\n", tool, code);
  return ok;
}

static int equal_files(const char *left, const char *right) {
  FILE *a = fopen(left, "rb"), *b = fopen(right, "rb");
  int equal = a && b;
  if (equal) {
    int x, y;
    do {
      x = fgetc(a);
      y = fgetc(b);
    } while (x == y && x != EOF);
    equal = x == y && !ferror(a) && !ferror(b);
  }
  if (a)
    fclose(a);
  if (b)
    fclose(b);
  return equal;
}

int main(void) {
  char directory[MAX_PATH];
  DWORD length = GetModuleFileNameA(NULL, directory, sizeof(directory));
  if (!length || length >= sizeof(directory))
    return 1;
  while (length && directory[length - 1] != '\\' && directory[length - 1] != '/')
    --length;
  directory[length] = '\0';
  if (_chdir(directory))
    return 2;
  if (!run("LLVM-AR", "rc PROBE.A CMROOT\\PROBE.O") ||
      !run("LLVM-AR", "r PROBE.A CMROOT\\PROBE.O") ||
      !run("LLVM-AR", "x PROBE.A") ||
      !equal_files("PROBE.O", "CMROOT\\PROBE.O"))
    return 3;
  if (!run("LLVM-OBJCOPY", "-O binary --only-section=.text PROBE.O RESULT.BIN") ||
      !equal_files("RESULT.BIN", "CMROOT\\EXPECTED.BIN"))
    return 4;
  if (!run("LLVM-RC", "/no-preprocess /FO RESULT.RES CMROOT\\PROBE.RC") ||
      !equal_files("RESULT.RES", "CMROOT\\EXPECTED.RES"))
    return 5;
  puts("WIN95_NATIVE_TOOLS_OK 37");
  return 37;
}
