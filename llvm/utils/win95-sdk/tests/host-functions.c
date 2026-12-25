// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <setjmp.h>
#include <math.h>
#include <stdio.h>
#include <windows.h>
#include <wchar.h>

static jmp_buf state;
static volatile int resumed;

static void transfer(void) {
  resumed = 1;
  longjmp(state, 37);
}

int main(int argc, char **argv) {
  (void)argv;
  if (argc == 2)
    return 37;
  int value = setjmp(state);
  if (!value)
    transfer();
  if (value != 37 || !resumed)
    return 1;

  WCHAR path[MAX_PATH], *part = NULL;
  if (!GetSystemDirectoryW(path, MAX_PATH) || !*path)
    return 2;
  DWORD required = SearchPathW(path, L"KERNEL32", L".DLL", 0, NULL, NULL);
  if (!required || required > MAX_PATH ||
      SearchPathW(path, L"KERNEL32", L".DLL", MAX_PATH, path, &part) !=
          required - 1 ||
      !part || _wcsicmp(part, L"KERNEL32.DLL"))
    return 3;

  void *page = VirtualAlloc(NULL, 4096, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE);
  DWORD previous = 0;
  MEMORY_BASIC_INFORMATION info;
  if (!page || !VirtualProtect(page, 4096, PAGE_READONLY, &previous) ||
      previous != PAGE_READWRITE || !VirtualQuery(page, &info, sizeof(info)) ||
      info.Protect != PAGE_READONLY || !VirtualFree(page, 0, MEM_RELEASE))
    return 4;

  volatile double number = 2.5;
  volatile double exponent = 3.0;
  if (round(number) != 3.0 || rint(number) != 2.0 || lround(-number) != -3 ||
      exp2(exponent) != 8.0)
    return 5;

  char module[MAX_PATH];
  DWORD length = GetModuleFileNameA(NULL, module, MAX_PATH);
  if (!length || length >= MAX_PATH ||
      !MultiByteToWideChar(CP_ACP, 0, module, -1, path, MAX_PATH))
    return 6;
  for (WCHAR *cursor = path; *cursor; ++cursor)
    if (*cursor == L'\\')
      *cursor = L'/';
  WCHAR command[] = L"SDKHELLO.EXE child";
  STARTUPINFOW startup = {sizeof(startup)};
  PROCESS_INFORMATION process;
  if (!CreateProcessW(path, command, NULL, NULL, FALSE, 0, NULL, NULL,
                      &startup, &process))
    return 7;
  DWORD code = 0;
  BOOL ok = WaitForSingleObject(process.hProcess, INFINITE) == WAIT_OBJECT_0 &&
            GetExitCodeProcess(process.hProcess, &code) && code == 37;
  CloseHandle(process.hThread);
  CloseHandle(process.hProcess);
  if (!ok)
    return 8;
  puts("WIN95_COMPAT_OK 37");
  return 37;
}
