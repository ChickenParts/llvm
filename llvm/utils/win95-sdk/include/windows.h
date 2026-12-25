// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_WINDOWS_H
#define __WIN95_SDK_WINDOWS_H

#include <stddef.h>
#include <winbase.h>
#include <windef.h>
#include <winerror.h>
#include <winuser.h>
#include <wingdi.h>
#include <winnt.h>
#include <winreg.h>

#ifndef UNICODE
#define TEXT(s) s
#define OSVERSIONINFO OSVERSIONINFOA
#define GetVersionEx GetVersionExA
#define LoadLibrary LoadLibraryA
#define CreateSemaphore CreateSemaphoreA
#define CreateEvent CreateEventA
#define CreateFileMapping CreateFileMappingA
#define WriteConsoleOutput WriteConsoleOutputA
#else
#define TEXT(s) L##s
#define OSVERSIONINFO OSVERSIONINFOW
#define GetVersionEx GetVersionExW
#define LoadLibrary LoadLibraryW
#define CreateSemaphore CreateSemaphoreW
#define CreateEvent CreateEventW
#define CreateFileMapping CreateFileMappingW
#endif
#define ZeroMemory(destination, size) __builtin_memset(destination, 0, size)

#if defined(__cplusplus)
#define WIN95_SDK_STATIC_ASSERT(condition, message)                            \
  static_assert(condition, message)
#else
#define WIN95_SDK_STATIC_ASSERT(condition, message)                            \
  _Static_assert(condition, message)
#endif

WIN95_SDK_STATIC_ASSERT(sizeof(WNDCLASSA) == 40, "WNDCLASSA ABI size");
WIN95_SDK_STATIC_ASSERT(sizeof(WIN32_FIND_DATAA) == 320,
                        "WIN32_FIND_DATAA ABI size");
WIN95_SDK_STATIC_ASSERT(sizeof(OVERLAPPED) == 20, "OVERLAPPED ABI size");
WIN95_SDK_STATIC_ASSERT(sizeof(CONSOLE_SCREEN_BUFFER_INFO) == 22,
                        "CONSOLE_SCREEN_BUFFER_INFO ABI size");
WIN95_SDK_STATIC_ASSERT(sizeof(MSG) == 28, "MSG ABI size");
WIN95_SDK_STATIC_ASSERT(sizeof(STARTUPINFOA) == 68, "STARTUPINFOA ABI size");
WIN95_SDK_STATIC_ASSERT(sizeof(PROCESS_INFORMATION) == 16,
                        "PROCESS_INFORMATION ABI size");
WIN95_SDK_STATIC_ASSERT(offsetof(WNDCLASSA, lpfnWndProc) == 4,
                        "WNDCLASSA.lpfnWndProc ABI offset");
WIN95_SDK_STATIC_ASSERT(offsetof(STARTUPINFOA, wShowWindow) == 48,
                        "STARTUPINFOA.wShowWindow ABI offset");
WIN95_SDK_STATIC_ASSERT(offsetof(STARTUPINFOA, hStdInput) == 56,
                        "STARTUPINFOA.hStdInput ABI offset");

#undef WIN95_SDK_STATIC_ASSERT

#endif /* __WIN95_SDK_WINDOWS_H */
