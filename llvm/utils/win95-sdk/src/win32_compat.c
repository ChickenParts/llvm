// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>
#include <windows.h>

// The Win95 filesystem is reached through the active ANSI code page. Reject
// substitution and best-fit mappings, since they could open a different file.
static BOOL narrow_path(LPCWSTR path, char output[MAX_PATH]) {
  if (!path) {
    SetLastError(ERROR_INVALID_PARAMETER);
    return FALSE;
  }
  BOOL used_default = FALSE;
  WCHAR roundtrip[MAX_PATH];
  UINT codepage = AreFileApisANSI() ? CP_ACP : CP_OEMCP;
  int count = WideCharToMultiByte(codepage, 0, path, -1, output, MAX_PATH, NULL,
                                  &used_default);
  if (!count)
    return FALSE;
  if (used_default ||
      !MultiByteToWideChar(codepage, 0, output, count, roundtrip, MAX_PATH) ||
      wcscmp(path, roundtrip)) {
    SetLastError(ERROR_NO_UNICODE_TRANSLATION);
    return FALSE;
  }
  return TRUE;
}

static DWORD wide_path_result(const char *path, DWORD capacity, LPWSTR buffer) {
  UINT codepage = AreFileApisANSI() ? CP_ACP : CP_OEMCP;
  int required = MultiByteToWideChar(codepage, 0, path, -1, NULL, 0);
  if (!required)
    return 0;
  if (capacity < (DWORD)required)
    return required;
  if (!buffer) {
    SetLastError(ERROR_INVALID_PARAMETER);
    return 0;
  }
  if (!MultiByteToWideChar(codepage, 0, path, -1, buffer, required))
    return 0;
  return required - 1;
}

DWORD WINAPI GetFullPathNameW(LPCWSTR path, DWORD capacity, LPWSTR buffer,
                              LPWSTR *file_part) {
  char input[MAX_PATH], result[MAX_PATH];
  char *part = NULL;
  if (!narrow_path(path, input))
    return 0;
  DWORD length = GetFullPathNameA(input, MAX_PATH, result, &part);
  if (!length)
    return 0;
  if (length >= MAX_PATH) {
    SetLastError(ERROR_BUFFER_OVERFLOW);
    return 0;
  }
  DWORD count = wide_path_result(result, capacity, buffer);
  if (file_part && count && count < capacity) {
    *file_part = NULL;
    if (part) {
      UINT codepage = AreFileApisANSI() ? CP_ACP : CP_OEMCP;
      int prefix = part == result
                       ? 0
                       : MultiByteToWideChar(codepage, 0, result,
                                             (int)(part - result), NULL, 0);
      if (!prefix && part != result)
        return 0;
      *file_part = buffer + prefix;
    }
  }
  return count;
}

DWORD WINAPI GetTempPathW(DWORD capacity, LPWSTR buffer) {
  char path[MAX_PATH];
  DWORD length = GetTempPathA(MAX_PATH, path);
  if (!length)
    return 0;
  if (length >= MAX_PATH) {
    SetLastError(ERROR_BUFFER_OVERFLOW);
    return 0;
  }
  return wide_path_result(path, capacity, buffer);
}

DWORD WINAPI GetFileAttributesW(LPCWSTR path) {
  char input[MAX_PATH];
  return narrow_path(path, input) ? GetFileAttributesA(input)
                                  : INVALID_FILE_ATTRIBUTES;
}

HANDLE WINAPI CreateFileW(LPCWSTR name, DWORD access, DWORD share,
                          LPSECURITY_ATTRIBUTES security, DWORD disposition,
                          DWORD flags, HANDLE template_file) {
  char input[MAX_PATH];
  if (!narrow_path(name, input))
    return INVALID_HANDLE_VALUE;
  return CreateFileA(input, access, share, security, disposition, flags,
                     template_file);
}

static BOOL convert_find_data(const WIN32_FIND_DATAA *source,
                              WIN32_FIND_DATAW *destination) {
  UINT codepage = AreFileApisANSI() ? CP_ACP : CP_OEMCP;
  destination->dwFileAttributes = source->dwFileAttributes;
  destination->ftCreationTime = source->ftCreationTime;
  destination->ftLastAccessTime = source->ftLastAccessTime;
  destination->ftLastWriteTime = source->ftLastWriteTime;
  destination->nFileSizeHigh = source->nFileSizeHigh;
  destination->nFileSizeLow = source->nFileSizeLow;
  destination->dwReserved0 = source->dwReserved0;
  destination->dwReserved1 = source->dwReserved1;
  return MultiByteToWideChar(codepage, 0, source->cFileName, -1,
                             destination->cFileName, MAX_PATH) &&
         MultiByteToWideChar(codepage, 0, source->cAlternateFileName, -1,
                             destination->cAlternateFileName, 14);
}

HANDLE WINAPI FindFirstFileW(LPCWSTR pattern, LPWIN32_FIND_DATAW data) {
  char input[MAX_PATH];
  WIN32_FIND_DATAA ansi;
  if (!data) {
    SetLastError(ERROR_INVALID_PARAMETER);
    return INVALID_HANDLE_VALUE;
  }
  if (!narrow_path(pattern, input))
    return INVALID_HANDLE_VALUE;
  HANDLE handle = FindFirstFileA(input, &ansi);
  if (handle == INVALID_HANDLE_VALUE)
    return handle;
  if (!convert_find_data(&ansi, data)) {
    DWORD error = GetLastError();
    FindClose(handle);
    SetLastError(error);
    return INVALID_HANDLE_VALUE;
  }
  return handle;
}

BOOL WINAPI FindNextFileW(HANDLE find, LPWIN32_FIND_DATAW data) {
  WIN32_FIND_DATAA ansi;
  if (!data) {
    SetLastError(ERROR_INVALID_PARAMETER);
    return FALSE;
  }
  return FindNextFileA(find, &ansi) && convert_find_data(&ansi, data);
}

HMODULE WINAPI LoadLibraryExW(LPCWSTR path, HANDLE file, DWORD flags) {
  char input[MAX_PATH];
  return narrow_path(path, input) ? LoadLibraryExA(input, file, flags) : NULL;
}

// The low two bits are reserved by the Win32 INIT_ONCE ABI. 0 means unused,
// 1 means busy, 2 means successfully initialized with the remaining bits
// holding the published context. Compiler-rt supplies 386-safe atomics.
BOOL WINAPI InitOnceExecuteOnce(PINIT_ONCE once, PINIT_ONCE_FN callback,
                                PVOID parameter, PVOID *context) {
  if (!once || !callback) {
    SetLastError(ERROR_INVALID_PARAMETER);
    return FALSE;
  }
  for (;;) {
    uintptr_t value = (uintptr_t)__atomic_load_n(&once->Ptr, __ATOMIC_ACQUIRE);
    if ((value & 3) == 2) {
      if (context)
        *context = (PVOID)(value & ~(uintptr_t)3);
      return TRUE;
    }
    if (value == 0) {
      PVOID expected = NULL;
      if (__atomic_compare_exchange_n(&once->Ptr, &expected, (PVOID)1, FALSE,
                                      __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE)) {
        PVOID result = NULL;
        BOOL ok = callback(once, parameter, &result);
        if (ok && ((uintptr_t)result & 3)) {
          SetLastError(ERROR_INVALID_PARAMETER);
          ok = FALSE;
        }
        __atomic_store_n(&once->Ptr, ok ? (PVOID)((uintptr_t)result | 2) : NULL,
                         __ATOMIC_RELEASE);
        if (ok && context)
          *context = result;
        return ok;
      }
    }
    Sleep(0);
  }
}

DWORD WINAPI GetCurrentDirectoryW(DWORD capacity, LPWSTR buffer) {
  char path[MAX_PATH];
  DWORD length = GetCurrentDirectoryA(MAX_PATH, path);
  if (!length)
    return 0;
  if (length >= MAX_PATH) {
    SetLastError(ERROR_BUFFER_OVERFLOW);
    return 0;
  }
  return wide_path_result(path, capacity, buffer);
}

BOOL WINAPI SetCurrentDirectoryW(LPCWSTR path) {
  char input[MAX_PATH];
  return narrow_path(path, input) && SetCurrentDirectoryA(input);
}

BOOL WINAPI SetFileAttributesW(LPCWSTR path, DWORD attributes) {
  char input[MAX_PATH];
  return narrow_path(path, input) && SetFileAttributesA(input, attributes);
}

BOOL WINAPI CreateDirectoryW(LPCWSTR path, LPSECURITY_ATTRIBUTES security) {
  char input[MAX_PATH];
  return narrow_path(path, input) && CreateDirectoryA(input, security);
}

BOOL WINAPI GetVersionExW(LPOSVERSIONINFOW info) {
  if (!info || info->dwOSVersionInfoSize != sizeof(*info)) {
    SetLastError(ERROR_INVALID_PARAMETER);
    return FALSE;
  }
  OSVERSIONINFOA ansi = {sizeof(ansi)};
  if (!GetVersionExA(&ansi))
    return FALSE;
  info->dwMajorVersion = ansi.dwMajorVersion;
  info->dwMinorVersion = ansi.dwMinorVersion;
  info->dwBuildNumber = ansi.dwBuildNumber;
  info->dwPlatformId = ansi.dwPlatformId;
  return MultiByteToWideChar(CP_ACP, 0, ansi.szCSDVersion, -1,
                             info->szCSDVersion, 128) != 0;
}

HMODULE WINAPI GetModuleHandleW(LPCWSTR name) {
  char input[MAX_PATH];
  if (!name)
    return GetModuleHandleA(NULL);
  return narrow_path(name, input) ? GetModuleHandleA(input) : NULL;
}

HMODULE WINAPI LoadLibraryW(LPCWSTR path) {
  char input[MAX_PATH];
  return narrow_path(path, input) ? LoadLibraryA(input) : NULL;
}

HANDLE WINAPI CreateEventW(LPSECURITY_ATTRIBUTES security, BOOL manual,
                           BOOL initial, LPCWSTR name) {
  char input[MAX_PATH];
  if (name && !narrow_path(name, input))
    return NULL;
  return CreateEventA(security, manual, initial, name ? input : NULL);
}

HANDLE WINAPI CreateSemaphoreW(LPSECURITY_ATTRIBUTES security, LONG initial,
                               LONG maximum, LPCWSTR name) {
  char input[MAX_PATH];
  if (name && !narrow_path(name, input))
    return NULL;
  return CreateSemaphoreA(security, initial, maximum, name ? input : NULL);
}

BOOL WINAPI GlobalMemoryStatusEx(LPMEMORYSTATUSEX status) {
  if (!status || status->dwLength != sizeof(*status)) {
    SetLastError(ERROR_INVALID_PARAMETER);
    return FALSE;
  }
  MEMORYSTATUS legacy = {sizeof(legacy)};
  GlobalMemoryStatus(&legacy);
  status->dwMemoryLoad = legacy.dwMemoryLoad;
  status->ullTotalPhys = legacy.dwTotalPhys;
  status->ullAvailPhys = legacy.dwAvailPhys;
  status->ullTotalPageFile = legacy.dwTotalPageFile;
  status->ullAvailPageFile = legacy.dwAvailPageFile;
  status->ullTotalVirtual = legacy.dwTotalVirtual;
  status->ullAvailVirtual = legacy.dwAvailVirtual;
  status->ullAvailExtendedVirtual = 0;
  return TRUE;
}

DWORD WINAPI FormatMessageW(DWORD flags, LPCVOID source, DWORD message,
                            DWORD language, LPWSTR buffer, DWORD size,
                            va_list *args) {
  // Wide insert arguments require processing the format as a wide string.
  // The legacy profile implements system/module messages with inserts ignored.
  if (!(flags & FORMAT_MESSAGE_IGNORE_INSERTS) || (flags & 0x400UL) ||
      !buffer) {
    SetLastError(ERROR_CALL_NOT_IMPLEMENTED);
    return 0;
  }
  char *ansi = NULL;
  DWORD length = FormatMessageA(flags | FORMAT_MESSAGE_ALLOCATE_BUFFER, source,
                                message, language, (LPSTR)&ansi, 0, args);
  if (!length)
    return 0;
  int required = MultiByteToWideChar(CP_ACP, 0, ansi, -1, NULL, 0);
  DWORD result = 0;
  if (required > 0) {
    LPWSTR destination = buffer;
    if (flags & FORMAT_MESSAGE_ALLOCATE_BUFFER) {
      DWORD capacity = size > (DWORD)required ? size : (DWORD)required;
      if (capacity > UINT32_MAX / sizeof(WCHAR)) {
        SetLastError(ERROR_NOT_ENOUGH_MEMORY);
        goto cleanup;
      }
      destination = LocalAlloc(LMEM_FIXED, capacity * sizeof(WCHAR));
      if (!destination)
        goto cleanup;
    } else if (size < (DWORD)required) {
      SetLastError(ERROR_INSUFFICIENT_BUFFER);
      goto cleanup;
    }
    if (MultiByteToWideChar(CP_ACP, 0, ansi, -1, destination, required)) {
      if (flags & FORMAT_MESSAGE_ALLOCATE_BUFFER)
        *(LPWSTR *)buffer = destination;
      result = required - 1;
    } else if (flags & FORMAT_MESSAGE_ALLOCATE_BUFFER) {
      LocalFree(destination);
    }
  }
cleanup:;
  DWORD error = GetLastError();
  LocalFree(ansi);
  if (!result)
    SetLastError(error);
  return result;
}

BOOLEAN WINAPI CreateSymbolicLinkW(LPCWSTR name, LPCWSTR target, DWORD flags) {
  // The Win95 filesystem has no symbolic-link operation.
  (void)name;
  (void)target;
  (void)flags;
  SetLastError(ERROR_NOT_SUPPORTED);
  return FALSE;
}

static char *narrow_text(LPCWSTR source) {
  if (!source)
    return NULL;
  int size = WideCharToMultiByte(CP_ACP, 0, source, -1, NULL, 0, NULL, NULL);
  if (!size)
    return NULL;
  char *result = malloc(size);
  if (!result) {
    SetLastError(ERROR_NOT_ENOUGH_MEMORY);
    return NULL;
  }
  BOOL substituted = FALSE;
  if (!WideCharToMultiByte(CP_ACP, 0, source, -1, result, size, NULL,
                           &substituted)) {
    DWORD error = GetLastError();
    free(result);
    SetLastError(error);
    return NULL;
  }
  if (substituted) {
    free(result);
    SetLastError(ERROR_NO_UNICODE_TRANSLATION);
    return NULL;
  }
  int wide_size = MultiByteToWideChar(CP_ACP, 0, result, -1, NULL, 0);
  WCHAR *roundtrip =
      wide_size > 0 ? malloc((size_t)wide_size * sizeof(WCHAR)) : NULL;
  if (!roundtrip ||
      !MultiByteToWideChar(CP_ACP, 0, result, -1, roundtrip, wide_size) ||
      wcscmp(source, roundtrip)) {
    BOOL allocated = roundtrip != NULL;
    free(roundtrip);
    free(result);
    SetLastError(allocated ? ERROR_NO_UNICODE_TRANSLATION
                           : ERROR_NOT_ENOUGH_MEMORY);
    return NULL;
  }
  free(roundtrip);
  return result;
}

BOOL WINAPI CreateProcessW(LPCWSTR application, LPWSTR command,
                           LPSECURITY_ATTRIBUTES process_security,
                           LPSECURITY_ATTRIBUTES thread_security, BOOL inherit,
                           DWORD flags, LPVOID environment, LPCWSTR directory,
                           LPSTARTUPINFOW startup,
                           LPPROCESS_INFORMATION process) {
  if (!startup || startup->cb != sizeof(*startup) || !process) {
    SetLastError(ERROR_INVALID_PARAMETER);
    return FALSE;
  }
  // A Unicode environment is a double-NUL-terminated block, not a string.
  // The baseline supports inherited environments and explicit ANSI blocks.
  if (environment && (flags & CREATE_UNICODE_ENVIRONMENT)) {
    SetLastError(ERROR_NOT_SUPPORTED);
    return FALSE;
  }
  char *app = NULL, *line = NULL, *cwd = NULL, *desktop = NULL, *title = NULL;
  BOOL ok = FALSE;
  if ((application && !(app = narrow_text(application))) ||
      (command && !(line = narrow_text(command))) ||
      (directory && !(cwd = narrow_text(directory))) ||
      (startup->lpDesktop && !(desktop = narrow_text(startup->lpDesktop))) ||
      (startup->lpTitle && !(title = narrow_text(startup->lpTitle))))
    goto done;
  // The original Win95 CreateProcessA requires native executable separators.
  for (char *cursor = app; cursor && *cursor; ++cursor)
    if (*cursor == '/')
      *cursor = '\\';
  STARTUPINFOA ansi;
  memcpy(&ansi, startup, sizeof(ansi));
  ansi.lpDesktop = desktop;
  ansi.lpTitle = title;
  ansi.lpReserved = NULL;
  if (startup->lpReserved) {
    SetLastError(ERROR_INVALID_PARAMETER);
    goto done;
  }
  ok = CreateProcessA(app, line, process_security, thread_security, inherit,
                      flags & ~CREATE_UNICODE_ENVIRONMENT, environment, cwd,
                      &ansi, process);
done:;
  DWORD error = GetLastError();
  free(app);
  free(line);
  free(cwd);
  free(desktop);
  free(title);
  SetLastError(error);
  return ok;
}

DWORD WINAPI GetShortPathNameW(LPCWSTR long_path, LPWSTR short_path,
                               DWORD capacity) {
  char input[MAX_PATH], output[MAX_PATH];
  if (!narrow_path(long_path, input))
    return 0;
  DWORD count = GetShortPathNameA(input, output, MAX_PATH);
  if (!count)
    return 0;
  if (count >= MAX_PATH) {
    SetLastError(ERROR_BUFFER_OVERFLOW);
    return 0;
  }
  return wide_path_result(output, capacity, short_path);
}

BOOL WINAPI LockFileEx(HANDLE file, DWORD flags, DWORD reserved,
                       DWORD length_low, DWORD length_high,
                       LPOVERLAPPED overlapped) {
  if (reserved || !overlapped || !(flags & LOCKFILE_EXCLUSIVE_LOCK) ||
      (flags & ~(LOCKFILE_EXCLUSIVE_LOCK | LOCKFILE_FAIL_IMMEDIATELY))) {
    SetLastError(ERROR_NOT_SUPPORTED);
    return FALSE;
  }
  do {
    if (LockFile(file, overlapped->Offset, overlapped->OffsetHigh, length_low,
                 length_high))
      return TRUE;
    if ((flags & LOCKFILE_FAIL_IMMEDIATELY) ||
        GetLastError() != ERROR_LOCK_VIOLATION)
      return FALSE;
    Sleep(10);
  } while (TRUE);
}

BOOL WINAPI UnlockFileEx(HANDLE file, DWORD reserved, DWORD length_low,
                         DWORD length_high, LPOVERLAPPED overlapped) {
  if (reserved || !overlapped) {
    SetLastError(ERROR_INVALID_PARAMETER);
    return FALSE;
  }
  return UnlockFile(file, overlapped->Offset, overlapped->OffsetHigh,
                    length_low, length_high);
}

HANDLE WINAPI CreateFileMappingW(HANDLE file, LPSECURITY_ATTRIBUTES security,
                                 DWORD protect, DWORD size_high, DWORD size_low,
                                 LPCWSTR name) {
  char *ansi = narrow_text(name);
  if (name && !ansi)
    return NULL;
  HANDLE result =
      CreateFileMappingA(file, security, protect, size_high, size_low, ansi);
  DWORD error = GetLastError();
  free(ansi);
  SetLastError(error);
  return result;
}

BOOL WINAPI WriteConsoleW(HANDLE console, LPCVOID buffer, DWORD count,
                          LPDWORD written, LPVOID reserved) {
  typedef BOOL(WINAPI * write_console)(HANDLE, LPCVOID, DWORD, LPDWORD, LPVOID);
  write_console native = (write_console)GetProcAddress(
      GetModuleHandleA("kernel32.dll"), "WriteConsoleW");
  if (native && native(console, buffer, count, written, reserved))
    return TRUE;
  if (native && GetLastError() != ERROR_CALL_NOT_IMPLEMENTED)
    return FALSE;
  if (reserved || count > INT32_MAX || (!buffer && count)) {
    SetLastError(ERROR_INVALID_PARAMETER);
    return FALSE;
  }
  if (!count) {
    if (written)
      *written = 0;
    return TRUE;
  }
  UINT codepage = GetConsoleOutputCP();
  BOOL substituted = FALSE;
  int size = WideCharToMultiByte(codepage, 0, buffer, count, NULL, 0, NULL,
                                 &substituted);
  char *ansi = size > 0 ? malloc(size) : NULL;
  if (!ansi || substituted ||
      !WideCharToMultiByte(codepage, 0, buffer, count, ansi, size, NULL,
                           &substituted) ||
      substituted) {
    free(ansi);
    SetLastError(ERROR_NO_UNICODE_TRANSLATION);
    return FALSE;
  }
  DWORD bytes = 0;
  BOOL ok = WriteConsoleA(console, ansi, size, &bytes, NULL);
  DWORD error = GetLastError();
  if (ok && written) {
    int chars =
        bytes ? MultiByteToWideChar(codepage, 0, ansi, bytes, NULL, 0) : 0;
    *written = chars;
  }
  free(ansi);
  if (!ok)
    SetLastError(error);
  return ok;
}

BOOL WINAPI ReadConsoleW(HANDLE console, LPVOID buffer, DWORD count,
                         LPDWORD read, LPVOID reserved) {
  typedef BOOL(WINAPI * read_console)(HANDLE, LPVOID, DWORD, LPDWORD, LPVOID);
  read_console native = (read_console)GetProcAddress(
      GetModuleHandleA("kernel32.dll"), "ReadConsoleW");
  if (native && native(console, buffer, count, read, reserved))
    return TRUE;
  if (native && GetLastError() != ERROR_CALL_NOT_IMPLEMENTED)
    return FALSE;
  if (reserved || !read || count > INT32_MAX || (!buffer && count)) {
    SetLastError(ERROR_INVALID_PARAMETER);
    return FALSE;
  }
  *read = 0;
  if (!count)
    return TRUE;
  char *ansi = malloc(count);
  if (!ansi) {
    SetLastError(ERROR_NOT_ENOUGH_MEMORY);
    return FALSE;
  }
  DWORD bytes = 0;
  BOOL ok = ReadConsoleA(console, ansi, count, &bytes, NULL);
  if (ok && bytes) {
    int chars = MultiByteToWideChar(GetConsoleCP(), MB_ERR_INVALID_CHARS, ansi,
                                    bytes, buffer, count);
    ok = chars != 0;
    if (ok)
      *read = chars;
  }
  DWORD error = GetLastError();
  free(ansi);
  if (!ok)
    SetLastError(error);
  return ok;
}

LPWSTR WINAPI GetEnvironmentStringsW(void) {
  LPSTR block = GetEnvironmentStringsA();
  if (!block)
    return NULL;
  const char *end = block;
  while (*end)
    end += strlen(end) + 1;
  size_t bytes = (size_t)(end - block) + 1;
  if (bytes == 1)
    bytes = 2;
  int required = bytes <= INT32_MAX
                     ? MultiByteToWideChar(CP_ACP, 0, block, bytes, NULL, 0)
                     : 0;
  LPWSTR result = required > 0
                      ? LocalAlloc(LMEM_FIXED, (SIZE_T)required * sizeof(WCHAR))
                      : NULL;
  if (result &&
      !MultiByteToWideChar(CP_ACP, 0, block, bytes, result, required)) {
    LocalFree(result);
    result = NULL;
  }
  DWORD error = GetLastError();
  FreeEnvironmentStringsA(block);
  if (!result)
    SetLastError(error);
  return result;
}

BOOL WINAPI FreeEnvironmentStringsW(LPWSTR block) {
  return LocalFree(block) == NULL;
}

static BOOL path_separator(WCHAR character) {
  return character == L'/' || character == L'\\';
}

DWORD WINAPI GetLongPathNameW(LPCWSTR short_path, LPWSTR long_path,
                              DWORD capacity) {
  if (!short_path || !*short_path) {
    SetLastError(ERROR_INVALID_NAME);
    return 0;
  }
  WCHAR result[MAX_PATH];
  size_t length = 0;
  LPCWSTR cursor = short_path;
  unsigned unc_root = 0;
  if (cursor[0] && cursor[1] == L':') {
    result[length++] = *cursor++;
    result[length++] = *cursor++;
  } else if (path_separator(cursor[0]) && path_separator(cursor[1])) {
    unc_root = 2;
  }
  while (*cursor) {
    if (path_separator(*cursor)) {
      if (length >= MAX_PATH - 1)
        goto too_long;
      result[length++] = *cursor++;
      continue;
    }
    LPCWSTR start = cursor;
    while (*cursor && !path_separator(*cursor)) {
      if (*cursor == L'*' || *cursor == L'?') {
        SetLastError(ERROR_INVALID_NAME);
        return 0;
      }
      ++cursor;
    }
    size_t component = cursor - start;
    if (component >= MAX_PATH - length)
      goto too_long;
    // Keep relative path components and the UNC server/share root intact.
    BOOL literal = unc_root || (component == 1 && start[0] == L'.') ||
                   (component == 2 && start[0] == L'.' && start[1] == L'.');
    wmemcpy(result + length, start, component);
    result[length + component] = L'\0';
    if (literal) {
      if (unc_root)
        --unc_root;
      length += component;
      continue;
    }
    WIN32_FIND_DATAW data;
    HANDLE search = FindFirstFileW(result, &data);
    if (search == INVALID_HANDLE_VALUE)
      return 0;
    FindClose(search);
    component = wcslen(data.cFileName);
    if (component >= MAX_PATH - length)
      goto too_long;
    wmemcpy(result + length, data.cFileName, component);
    length += component;
  }
  result[length] = L'\0';
  if (capacity <= length)
    return (DWORD)length + 1;
  if (!long_path) {
    SetLastError(ERROR_INVALID_PARAMETER);
    return 0;
  }
  wmemcpy(long_path, result, length + 1);
  return (DWORD)length;
too_long:
  SetLastError(ERROR_BUFFER_OVERFLOW);
  return 0;
}

UINT WINAPI GetSystemDirectoryW(LPWSTR buffer, UINT capacity) {
  char path[MAX_PATH];
  UINT length = GetSystemDirectoryA(path, MAX_PATH);
  if (!length)
    return 0;
  if (length >= MAX_PATH) {
    SetLastError(ERROR_BUFFER_OVERFLOW);
    return 0;
  }
  return wide_path_result(path, capacity, buffer);
}

DWORD WINAPI SearchPathW(LPCWSTR path, LPCWSTR file, LPCWSTR extension,
                          DWORD capacity, LPWSTR buffer, LPWSTR *file_part) {
  char search[MAX_PATH], input[MAX_PATH], suffix[MAX_PATH], result[MAX_PATH];
  char *part = NULL;
  if ((path && !narrow_path(path, search)) || !narrow_path(file, input) ||
      (extension && !narrow_path(extension, suffix)))
    return 0;
  DWORD length = SearchPathA(path ? search : NULL, input,
                             extension ? suffix : NULL, MAX_PATH, result, &part);
  if (!length)
    return 0;
  if (length >= MAX_PATH) {
    SetLastError(ERROR_BUFFER_OVERFLOW);
    return 0;
  }
  DWORD count = wide_path_result(result, capacity, buffer);
  if (file_part && count && count < capacity) {
    *file_part = NULL;
    if (part) {
      UINT codepage = AreFileApisANSI() ? CP_ACP : CP_OEMCP;
      int prefix = part == result ? 0 : MultiByteToWideChar(
          codepage, 0, result, (int)(part - result), NULL, 0);
      if (!prefix && part != result)
        return 0;
      *file_part = buffer + prefix;
    }
  }
  return count;
}
