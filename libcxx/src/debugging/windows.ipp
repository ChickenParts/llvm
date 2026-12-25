// -*- C++ -*-
//===----------------------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <__config>
#include <debugging>
#include <windows.h>

_LIBCPP_BEGIN_NAMESPACE_STD

_LIBCPP_BEGIN_EXPLICIT_ABI_ANNOTATIONS

[[gnu::weak]] bool is_debugger_present() noexcept {
#if defined(_LIBCPP_WIN95_RUNTIME)
  using query = BOOL(WINAPI*)();
  auto function = reinterpret_cast<query>(GetProcAddress(GetModuleHandleA("KERNEL32.DLL"), "IsDebuggerPresent"));
  return function && function();
#else
  return ::IsDebuggerPresent();
#endif
}

_LIBCPP_END_EXPLICIT_ABI_ANNOTATIONS

_LIBCPP_END_NAMESPACE_STD
