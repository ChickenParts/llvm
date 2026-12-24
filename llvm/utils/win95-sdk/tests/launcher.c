//===-- launcher.c - Launch Win95 GUI SDK acceptance -----------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdio.h>
#include <windows.h>

int main(void) {
  char path[MAX_PATH];
  DWORD length = GetModuleFileNameA(NULL, path, MAX_PATH);
  if (length == 0 || length >= MAX_PATH)
    return 21;
  while (length && path[length - 1] != '\\' && path[length - 1] != '/')
    --length;
  const char name[] = "SDKGUI.EXE";
  if (length + sizeof(name) > sizeof(path))
    return 22;
  for (unsigned int index = 0; index < sizeof(name); ++index)
    path[length + index] = name[index];
  length += sizeof(name) - 1;

  char command[MAX_PATH + 32];
  unsigned int position = 0;
  command[position++] = '"';
  for (unsigned int index = 0; index < length; ++index)
    command[position++] = path[index];
  command[position++] = '"';
  const char args[] = " sdk-argument";
  for (unsigned int index = 0; index < sizeof(args); ++index)
    command[position++] = args[index];

  STARTUPINFOA startup = {0};
  startup.cb = sizeof(startup);
  startup.dwFlags = STARTF_USESHOWWINDOW;
  startup.wShowWindow = SW_HIDE;
  PROCESS_INFORMATION process = {0};
  if (!CreateProcessA(path, command, NULL, NULL, FALSE, 0, NULL, NULL, &startup,
                      &process)) {
    printf("WIN95_GUI_LAUNCH_FAIL %lu\n", (unsigned long)GetLastError());
    return 23;
  }
  DWORD exit_code = 0;
  BOOL waited = WaitForSingleObject(process.hProcess, INFINITE) == WAIT_OBJECT_0;
  BOOL got_exit = GetExitCodeProcess(process.hProcess, &exit_code);
  CloseHandle(process.hThread);
  CloseHandle(process.hProcess);
  if (!waited || !got_exit)
    return 24;
  if (exit_code != 37) {
    printf("WIN95_GUI_CHILD_FAIL %lu\n", (unsigned long)exit_code);
    return (int)exit_code;
  }
  if (printf("WIN95_GUI_DLL_OK 37\n") <= 0 || fflush(stdout) != 0)
    return 25;
  return 37;
}
