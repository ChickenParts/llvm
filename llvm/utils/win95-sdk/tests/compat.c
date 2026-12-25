// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <direct.h>
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <wchar.h>
#include <windows.h>

static INIT_ONCE once = INIT_ONCE_STATIC_INIT;
static unsigned calls;
static unsigned context_value;

static BOOL WINAPI initialize(PINIT_ONCE state, void *parameter,
                              void **result) {
  (void)state;
  (void)parameter;
  ++calls;
  context_value = 37;
  *result = &context_value;
  return TRUE;
}

static DWORD WINAPI worker(void *unused) {
  (void)unused;
  void *result = NULL;
  if (!InitOnceExecuteOnce(&once, initialize, NULL, &result) ||
      result != &context_value || context_value != 37)
    return 1;
  return 0;
}

int main(int argc, char **argv) {
  if (argc == 2 && strcmp(argv[1], "child") == 0)
    return 31;
  char directory[MAX_PATH];
  DWORD path_length = GetModuleFileNameA(NULL, directory, sizeof(directory));
  if (!path_length || path_length >= sizeof(directory))
    return 1;
  while (path_length && directory[path_length - 1] != '\\' &&
         directory[path_length - 1] != '/')
    --path_length;
  directory[path_length] = '\0';
  if (_chdir(directory))
    return 1;
  HANDLE a = CreateThread(NULL, 0, worker, NULL, 0, NULL);
  HANDLE b = CreateThread(NULL, 0, worker, NULL, 0, NULL);
  if (!a || !b)
    return 2;
  HANDLE threads[] = {a, b};
  if (WaitForMultipleObjects(2, threads, TRUE, INFINITE) != WAIT_OBJECT_0)
    return 3;
  for (int i = 0; i < 2; ++i) {
    DWORD code = 1;
    if (!GetExitCodeThread(threads[i], &code) || code ||
        !CloseHandle(threads[i]))
      return 4;
  }
  if (worker(NULL) || calls != 1)
    return 5;
  WCHAR path[MAX_PATH], *part = NULL;
  DWORD required = GetFullPathNameW(L"COMPAT.TMP", 0, NULL, NULL);
  if (!required || required > MAX_PATH ||
      GetFullPathNameW(L"COMPAT.TMP", MAX_PATH, path, &part) != required - 1 ||
      !part || wcscmp(part, L"COMPAT.TMP"))
    return 6;
  HANDLE file = CreateFileW(path, GENERIC_WRITE, FILE_SHARE_READ, NULL,
                            CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
  DWORD count = 0;
  if (file == INVALID_HANDLE_VALUE ||
      !WriteFile(file, "abc", 3, &count, NULL) || count != 3 ||
      !CloseHandle(file))
    return 7;
  WIN32_FIND_DATAW found;
  HANDLE search = FindFirstFileW(path, &found);
  if (search == INVALID_HANDLE_VALUE || found.nFileSizeLow != 3 ||
      wcscmp(found.cFileName, L"COMPAT.TMP") || !FindClose(search) ||
      GetFileAttributesW(path) == INVALID_FILE_ATTRIBUTES ||
      remove("COMPAT.TMP"))
    return 8;
  if (rand_s(&context_value) != ENOSYS || context_value != 0)
    return 14;
  LPWSTR environment = GetEnvironmentStringsW();
  if (!environment || !*environment || !FreeEnvironmentStringsW(environment))
    return 15;
  LPWSTR message = NULL;
  if (!FormatMessageW(
          FORMAT_MESSAGE_ALLOCATE_BUFFER | FORMAT_MESSAGE_FROM_SYSTEM |
              FORMAT_MESSAGE_IGNORE_INSERTS,
          NULL, ERROR_FILE_NOT_FOUND, 0, (LPWSTR)&message, 0, NULL) ||
      !message || !*message)
    return 16;
  LocalFree(message);
  MEMORYSTATUSEX memory = {sizeof(memory)};
  if (!GlobalMemoryStatusEx(&memory) || !memory.ullTotalPhys ||
      memory.ullAvailPhys > memory.ullTotalPhys)
    return 9;
  HKEY key;
  if (RegOpenKeyExA(HKEY_LOCAL_MACHINE, "Software", 0, KEY_READ, &key) ||
      RegCloseKey(key))
    return 10;
  time_t epoch = 0;
  struct tm calendar;
  if (gmtime_s(&calendar, &epoch) || calendar.tm_year != 70 ||
      calendar.tm_mon != 0 || calendar.tm_mday != 1)
    return 11;
  STARTUPINFOW startup = {sizeof(startup)};
  PROCESS_INFORMATION process;
  WCHAR command[] = L"SDKHELLO.EXE child";
  if (!CreateProcessW(L"SDKHELLO.EXE", command, NULL, NULL, FALSE, 0, NULL,
                      NULL, &startup, &process))
    return 12;
  DWORD code = 1;
  if (WaitForSingleObject(process.hProcess, INFINITE) != WAIT_OBJECT_0 ||
      !GetExitCodeProcess(process.hProcess, &code) || code != 31)
    return 13;
  CloseHandle(process.hThread);
  CloseHandle(process.hProcess);
  printf("WIN95_COMPAT_OK 37\n");
  return 37;
}
