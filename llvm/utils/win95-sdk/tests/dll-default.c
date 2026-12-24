//===-- dll-default.c - Win95 SDK default DLL entry acceptance -----------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdlib.h>
#include <windows.h>

static unsigned initialized;
static HANDLE cleanup_event;
static HANDLE destructor_event;

__attribute__((constructor)) static void initialize(void) { ++initialized; }

__attribute__((destructor)) static void finalize(void) {
  if (destructor_event)
    SetEvent(destructor_event);
}

static void on_cleanup(void) {
  if (cleanup_event)
    SetEvent(cleanup_event);
}

// Deliberately no DllMain: the SDK must supply its default notification
// callback, while still running this module's constructor and cleanup.
__declspec(dllexport) int __cdecl sdk_default_probe(HANDLE cleanup,
                                                     HANDLE destructor,
                                                     int input) {
  if (initialized != 1 || !cleanup || !destructor || atexit(on_cleanup) != 0)
    return -1;
  cleanup_event = cleanup;
  destructor_event = destructor;
  return input + 18;
}
