//===-- gui.c - Win95 SDK WinMain and message dispatch acceptance ----------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <windows.h>

static int delivered;
static int destroyed;

static LRESULT CALLBACK window_proc(HWND window, UINT message, WPARAM wparam,
                                    LPARAM lparam) {
  if (message == WM_APP + 1) {
    if (wparam == 0x1234 && lparam == 0x5678)
      delivered = 1;
    if (!DestroyWindow(window))
      PostQuitMessage(16);
    return 0;
  }
  if (message == WM_DESTROY) {
    destroyed = 1;
    PostQuitMessage(0);
    return 0;
  }
  return DefWindowProcA(window, message, wparam, lparam);
}

static int same_text(const char *left, const char *right) {
  while (*left && *left == *right) {
    ++left;
    ++right;
  }
  return *left == *right;
}

static int companion_path(char path[MAX_PATH], const char *name) {
  DWORD count = GetModuleFileNameA(NULL, path, MAX_PATH);
  if (count == 0 || count >= MAX_PATH)
    return 0;
  while (count && path[count - 1] != '\\' && path[count - 1] != '/')
    --count;
  while (*name && count + 1 < MAX_PATH)
    path[count++] = *name++;
  if (*name)
    return 0;
  path[count] = 0;
  return 1;
}

int WINAPI WinMain(HINSTANCE instance, HINSTANCE previous, LPSTR tail,
                   int show) {
  if (!instance || previous || !tail || !same_text(tail, "sdk-argument") ||
      show != SW_HIDE)
    return 10;

  char dll_path[MAX_PATH];
  if (!companion_path(dll_path, "SDKTEST.DLL"))
    return 11;
  HMODULE module = LoadLibraryA(dll_path);
  if (!module)
    return 12;
  typedef int(__cdecl *probe_fn)(HANDLE, HANDLE, int);
  probe_fn probe = (probe_fn)GetProcAddress(module, "sdk_probe");
  HANDLE detached = CreateEventA(NULL, TRUE, FALSE, NULL);
  HANDLE cleaned = CreateEventA(NULL, TRUE, FALSE, NULL);
  if (!probe || !detached || !cleaned || probe(detached, cleaned, 19) != 37)
    return 13;
  if (!FreeLibrary(module) ||
      WaitForSingleObject(detached, 0) != WAIT_OBJECT_0 ||
      WaitForSingleObject(cleaned, 0) != WAIT_OBJECT_0)
    return 14;
  CloseHandle(cleaned);
  CloseHandle(detached);

  // A failed process-attach must roll back the DLL's registered C cleanup
  // and deliver the user's detach notification.
  detached = CreateEventA(NULL, TRUE, FALSE, "Win95SdkFailDetach");
  cleaned = CreateEventA(NULL, TRUE, FALSE, "Win95SdkFailCleanup");
  if (!detached || !cleaned || !companion_path(dll_path, "SDKFAIL.DLL"))
    return 19;
  HMODULE failed = LoadLibraryA(dll_path);
  if (failed) {
    FreeLibrary(failed);
    return 20;
  }
  if (WaitForSingleObject(detached, 0) != WAIT_OBJECT_0 ||
      WaitForSingleObject(cleaned, 0) != WAIT_OBJECT_0)
    return 26;
  CloseHandle(cleaned);
  CloseHandle(detached);

  // A DLL can omit DllMain entirely. Its CRT constructors, registered exit
  // callbacks and destructors must still run on each load/unload cycle.
  if (!companion_path(dll_path, "SDKDEF.DLL"))
    return 27;
  for (unsigned cycle = 0; cycle < 2; ++cycle) {
    module = LoadLibraryA(dll_path);
    if (!module)
      return 28;
    probe = (probe_fn)GetProcAddress(module, "sdk_default_probe");
    cleaned = CreateEventA(NULL, TRUE, FALSE, NULL);
    HANDLE finalized = CreateEventA(NULL, TRUE, FALSE, NULL);
    if (!probe || !cleaned || !finalized ||
        probe(cleaned, finalized, 19) != 37)
      return 29;
    if (!FreeLibrary(module) ||
        WaitForSingleObject(cleaned, 0) != WAIT_OBJECT_0 ||
        WaitForSingleObject(finalized, 0) != WAIT_OBJECT_0)
      return 30;
    CloseHandle(finalized);
    CloseHandle(cleaned);
  }

  static const char class_name[] = "Win95SdkProbe";
  WNDCLASSA window_class = {0};
  window_class.lpfnWndProc = window_proc;
  window_class.hInstance = instance;
  window_class.lpszClassName = class_name;
  if (!RegisterClassA(&window_class))
    return 15;
  HWND window = CreateWindowExA(0, class_name, "Win95 SDK", WS_OVERLAPPEDWINDOW,
                                0, 0, 160, 80, NULL, NULL, instance, NULL);
  if (!window || !PostMessageA(window, WM_APP + 1, 0x1234, 0x5678))
    return 16;

  MSG message;
  int result;
  while ((result = GetMessageA(&message, NULL, 0, 0)) > 0) {
    TranslateMessage(&message);
    DispatchMessageA(&message);
  }
  if (result < 0 || message.wParam != 0 || !delivered || !destroyed)
    return 17;
  if (!UnregisterClassA(class_name, instance))
    return 18;
  return 37;
}
