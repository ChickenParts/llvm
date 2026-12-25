// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <direct.h>
#include <stdio.h>
#include <string.h>
#include <windows.h>

static int write_file(const char *name, const char *data) {
  FILE *file = fopen(name, "wb");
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

static int run_cmake(const char *arguments) {
  STARTUPINFOA startup = {sizeof(startup)};
  PROCESS_INFORMATION process;
  startup.dwFlags = STARTF_USESTDHANDLES;
  startup.hStdInput = GetStdHandle(STD_INPUT_HANDLE);
  startup.hStdOutput = GetStdHandle(STD_OUTPUT_HANDLE);
  startup.hStdError = startup.hStdOutput;
  char command[768];
  int count = snprintf(command, sizeof(command), "CMROOT\\BIN\\CMAKE.EXE %s",
                       arguments);
  if (count < 0 || (size_t)count >= sizeof(command))
    return 0;
  if (!CreateProcessA("CMROOT\\BIN\\CMAKE.EXE", command, NULL, NULL, TRUE, 0,
                      NULL, NULL, &startup, &process)) {
    printf("CMake launch failed (%lu): %s\n", GetLastError(), arguments);
    return 0;
  }
  DWORD code = 1;
  int ok = WaitForSingleObject(process.hProcess, INFINITE) == WAIT_OBJECT_0 &&
           GetExitCodeProcess(process.hProcess, &code) && code == 0;
  CloseHandle(process.hThread);
  CloseHandle(process.hProcess);
  if (!ok)
    printf("CMake failed (%lu): %s\n", code, arguments);
  return ok;
}

int main(void) {
  char directory[MAX_PATH], ninja[MAX_PATH], configure[768];
  DWORD length = GetModuleFileNameA(NULL, directory, sizeof(directory));
  if (!length || length >= sizeof(directory))
    return 1;
  while (length && directory[length - 1] != '\\' &&
         directory[length - 1] != '/')
    --length;
  directory[length] = '\0';
  if (_chdir(directory))
    return 2;
  length = GetFullPathNameA("CMROOT\\BIN\\NINJA.EXE", MAX_PATH, ninja, NULL);
  if (!length || length >= MAX_PATH)
    return 3;
  for (char *p = ninja; *p; ++p)
    if (*p == '\\')
      *p = '/';
  int count =
      snprintf(configure, sizeof(configure),
               "-S . -B OUT -G Ninja -DCMAKE_MAKE_PROGRAM=\"%s\"", ninja);
  if (count < 0 || (size_t)count >= sizeof(configure))
    return 4;
  if (!write_file("CMakeLists.txt",
                  "cmake_minimum_required(VERSION 3.13)\n"
                  "project(Win95Probe NONE)\n"
                  "get_filename_component(input_file INPUT.TXT ABSOLUTE "
                  "BASE_DIR ${CMAKE_CURRENT_SOURCE_DIR})\n"
                  "add_custom_command(OUTPUT result.txt\n"
                  " COMMAND ${CMAKE_COMMAND} -E copy_if_different "
                  "${input_file} result.txt\n"
                  " DEPENDS ${input_file} VERBATIM)\n"
                  "add_custom_target(check ALL DEPENDS result.txt)\n") ||
      !write_file("INPUT.TXT", "first") || !run_cmake("--version"))
    return 5;
  if (!run_cmake(configure))
    return 6;
  if (!run_cmake("--build OUT") || !contents_equal("OUT\\result.txt", "first"))
    return 7;
  if (!run_cmake("--build OUT") || !contents_equal("OUT\\result.txt", "first"))
    return 8;
  Sleep(2200);
  if (!write_file("INPUT.TXT", "second") || !run_cmake("--build OUT") ||
      !contents_equal("OUT\\result.txt", "second"))
    return 9;
  printf("WIN95_NATIVE_CMAKE_OK 37\n");
  return 37;
}
