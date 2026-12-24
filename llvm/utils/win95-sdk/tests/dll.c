//===-- dll.c - Win95 SDK DLL acceptance ----------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdlib.h>
#include <windows.h>

static unsigned int attach_count;
static HANDLE detach_event;
static HANDLE cleanup_event;

static void on_cleanup(void) {
  if (cleanup_event)
    SetEvent(cleanup_event);
}

BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason, LPVOID reserved) {
  (void)instance;
  (void)reserved;
  if (reason == DLL_PROCESS_ATTACH) {
    ++attach_count;
    if (atexit(on_cleanup) != 0)
      return FALSE;
  } else if (reason == DLL_PROCESS_DETACH) {
    if (detach_event)
      SetEvent(detach_event);
  }
  return TRUE;
}

__declspec(dllexport) int __cdecl sdk_probe(HANDLE detach, HANDLE cleanup,
                                             int input) {
  if (attach_count != 1 || !detach || !cleanup)
    return -1;
  detach_event = detach;
  cleanup_event = cleanup;
  return input + 18;
}
