//===-- dll-fail.c - Win95 SDK failed DLL attach acceptance ----------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdlib.h>
#include <windows.h>

static HANDLE detach_event;
static HANDLE cleanup_event;

static void on_cleanup(void) {
  if (cleanup_event) {
    SetEvent(cleanup_event);
    CloseHandle(cleanup_event);
    cleanup_event = NULL;
  }
}

BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason, LPVOID reserved) {
  (void)instance;
  (void)reserved;
  if (reason == DLL_PROCESS_ATTACH) {
    detach_event = CreateEventA(NULL, TRUE, FALSE, "Win95SdkFailDetach");
    cleanup_event = CreateEventA(NULL, TRUE, FALSE, "Win95SdkFailCleanup");
    if (!detach_event || !cleanup_event || atexit(on_cleanup) != 0) {
      if (cleanup_event) {
        CloseHandle(cleanup_event);
        cleanup_event = NULL;
      }
    }
    return FALSE;
  }
  if (reason == DLL_PROCESS_DETACH && detach_event) {
    SetEvent(detach_event);
    CloseHandle(detach_event);
    detach_event = NULL;
  }
  return TRUE;
}

__declspec(dllexport) int __cdecl sdk_fail_probe(void) { return 0; }
