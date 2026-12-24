// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_WINDOWS_H
#define __WIN95_SDK_WINDOWS_H

#include <stddef.h>
#include <windef.h>
#include <winbase.h>
#include <winuser.h>

#if defined(__cplusplus)
#define WIN95_SDK_STATIC_ASSERT(condition, message) \
  static_assert(condition, message)
#else
#define WIN95_SDK_STATIC_ASSERT(condition, message) \
  _Static_assert(condition, message)
#endif

WIN95_SDK_STATIC_ASSERT(sizeof(WNDCLASSA) == 40, "WNDCLASSA ABI size");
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
