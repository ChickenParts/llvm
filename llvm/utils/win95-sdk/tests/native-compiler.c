// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <direct.h>
#include <stdio.h>
#include <windows.h>

static int run(const char *path, const char *arguments, DWORD expected) {
  char command[1024];
  snprintf(command, sizeof(command), "\"%s\" %s", path, arguments);
  STARTUPINFOA startup = {sizeof(startup)};
  startup.dwFlags = STARTF_USESTDHANDLES;
  startup.hStdInput = GetStdHandle(STD_INPUT_HANDLE);
  startup.hStdOutput = GetStdHandle(STD_OUTPUT_HANDLE);
  startup.hStdError = startup.hStdOutput;
  PROCESS_INFORMATION process;
  printf("Running %s %s\n", path, arguments);
  fflush(stdout);
  if (!CreateProcessA(path, command, NULL, NULL, TRUE, 0, NULL, NULL, &startup,
                      &process)) {
    printf("Launch failed: %lu\n", GetLastError());
    return 0;
  }
  DWORD code = 1;
  int success = WaitForSingleObject(process.hProcess, INFINITE) == WAIT_OBJECT_0 &&
                GetExitCodeProcess(process.hProcess, &code) && code == expected;
  CloseHandle(process.hThread);
  CloseHandle(process.hProcess);
  printf("Exit=%lu expected=%lu\n", code, expected);
  return success;
}

static int write_source(const char *name, const char *text) {
  FILE *file = fopen(name, "w");
  if (!file)
    return 0;
  int result = fputs(text, file) >= 0;
  return fclose(file) == 0 && result;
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
  if (!write_source("HELLO.C", "#include <stdio.h>\n#include <windows.h>\n"
                              "constexpr int expected = 37;\n"
                              "static_assert(expected == 37);\n"
                              "int main(void) { puts(\"HOSTED_C23\"); return expected; }\n") ||
      !write_source("HELLO.CPP", "#include <string>\n"
                               "int main() { std::string s = \"hello\"; return s.size() == 5 ? 37 : 1; }\n"))
    return 3;
  const char *clang = "CMROOT\\BIN\\CLANG.EXE";
  if (!run(clang, "--version", 0) ||
      !run(clang, "--target=i386-pc-windows-gnu --config=win95-i386.cfg "
                  "-x c -std=c23 -Oz HELLO.C -o HELLO.EXE", 0) ||
      !run("HELLO.EXE", "", 37) ||
      !run(clang, "--driver-mode=g++ --target=i386-pc-windows-gnu "
                  "--config=win95-i386.cfg -std=c++23 -Oz HELLO.CPP -o CXX.EXE", 0) ||
      !run("CXX.EXE", "", 37))
    return 4;
  puts("WIN95_HOSTED_COMPILER_OK 37");
  return 37;
}
