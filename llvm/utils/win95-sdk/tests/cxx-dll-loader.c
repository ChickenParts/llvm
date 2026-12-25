// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <stdio.h>
#include <windows.h>

typedef int (__cdecl *probe_function)(HANDLE);

int main(void) {
  // Stock Win95 has a small TLS-index pool. More than 64 unloads also catch
  // leaked per-module TLS indices, mutexes and thread-registry state.
  for (unsigned i = 0; i < 80; ++i) {
    HANDLE event = CreateEventA(NULL, TRUE, FALSE, NULL);
    HMODULE module = LoadLibraryA("CXXDLL.DLL");
    if (!event || !module)
      return 1;
    probe_function probe = (probe_function)GetProcAddress(module, "sdk_cxx_dll_probe");
    if (!probe || probe(event) != 37)
      return 2;
    if (!FreeLibrary(module) || WaitForSingleObject(event, 0) != WAIT_OBJECT_0)
      return 3;
    if (!CloseHandle(event))
      return 4;
  }
  printf("WIN95_CXX_DLL_OK 37\n");
  return 37;
}
