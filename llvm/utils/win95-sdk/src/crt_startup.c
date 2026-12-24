//===-- crt_startup.c - Windows 95 i386 C startup ------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdbool.h>
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <windows.h>

typedef void(__cdecl *initializer)(void);

// lld-link /lldmingw emits a leading -1 and a trailing null in each table.
extern initializer __CTOR_LIST__[];
extern initializer __DTOR_LIST__[];

struct exit_handler {
  initializer run;
  struct exit_handler *next;
};

static struct exit_handler *handlers;
static bool initialized;
static bool terminated;

static_assert(sizeof(FILE) == 32, "expected Chicago's legacy MSVCRT FILE");
static_assert(offsetof(FILE, _file) == 16,
              "expected Chicago's legacy MSVCRT FILE descriptor offset");
static_assert(sizeof(DWORD) == 4, "expected Win32 DWORD");
static_assert(sizeof(HINSTANCE) == 4, "expected Win32 HINSTANCE");

// MSVCRT40 does not export aligned allocation. Keep the original allocation
// immediately before the aligned result so allocation and freeing both use
// the legacy CRT heap, including for C++ over-aligned new/delete.
void *__cdecl _aligned_malloc(size_t size, size_t alignment) {
  if (!alignment || (alignment & (alignment - 1))) {
    errno = EINVAL;
    return NULL;
  }
  if (alignment < sizeof(void *))
    alignment = sizeof(void *);
  size_t overhead = alignment - 1 + sizeof(void *);
  if (size > SIZE_MAX - overhead) {
    errno = ENOMEM;
    return NULL;
  }
  void *allocation = malloc(size + overhead);
  if (!allocation)
    return NULL;
  uintptr_t address = (uintptr_t)allocation + sizeof(void *);
  void **result = (void **)((address + alignment - 1) & ~(alignment - 1));
  result[-1] = allocation;
  return result;
}

void __cdecl _aligned_free(void *ptr) {
  if (ptr)
    free(((void **)ptr)[-1]);
}

int __cdecl atexit(initializer run) {
  struct exit_handler *handler = malloc(sizeof(*handler));
  if (handler == NULL)
    return -1;
  handler->run = run;
  handler->next = handlers;
  handlers = handler;
  return 0;
}

static void run_termination_handlers(void) {
  if (terminated)
    return;
  terminated = true;

  while (handlers != NULL) {
    struct exit_handler *handler = handlers;
    initializer run = handler->run;
    handlers = handler->next;
    free(handler);
    run();
  }

  if (initialized) {
    for (initializer *dtor = __DTOR_LIST__ + 1; *dtor != NULL; ++dtor)
      (*dtor)();
    initialized = false;
  }
}

_Noreturn void __cdecl exit(int status) {
  run_termination_handlers();
  fflush(NULL);
  ExitProcess((unsigned)status);
}

// Clang's GNU Windows code may call __main before entering main or WinMain.
void __cdecl __main(void) {
  if (initialized || terminated)
    return;
  initialized = true;
  initializer *first = __CTOR_LIST__ + 1;
  initializer *end = first;
  while (*end != NULL)
    ++end;
  while (end != first)
    (*--end)();
}

#if defined(WIN95_CRT_GUI)

int WINAPI WinMain(HINSTANCE instance, HINSTANCE previous, LPSTR command_tail,
                   int show_command);

static bool is_command_space(char ch) { return ch == ' ' || ch == '\t'; }

// GetCommandLineA returns the executable name followed by the application
// command tail. The executable path can contain spaces when it is quoted;
// leave all quoting in the application tail untouched for WinMain.
static LPSTR get_command_tail(LPSTR command_line) {
  LPSTR cursor = command_line;
  if (*cursor == '"') {
    ++cursor;
    while (*cursor != '\0' && *cursor != '"')
      ++cursor;
    if (*cursor == '"')
      ++cursor;
  } else {
    while (*cursor != '\0' && !is_command_space(*cursor))
      ++cursor;
  }

  while (is_command_space(*cursor))
    ++cursor;
  return cursor;
}

_Noreturn void __cdecl WinMainCRTStartup(void) {
  HINSTANCE instance = GetModuleHandleA(NULL);
  LPSTR command_line = GetCommandLineA();
  if (instance == NULL || command_line == NULL)
    ExitProcess(255);

  STARTUPINFOA startup = {0};
  startup.cb = sizeof(startup);
  GetStartupInfoA(&startup);
  int show_command = (startup.dwFlags & STARTF_USESHOWWINDOW)
                         ? startup.wShowWindow
                         : SW_SHOWDEFAULT;

  __main();
  exit(WinMain(instance, NULL, get_command_tail(command_line), show_command));
}

#elif defined(WIN95_CRT_DLL)

// COFF weak external aliases allow an ordinary user-defined DllMain to
// replace this fallback. Keep the CRT entry separate so a DLL without a
// notification callback still receives constructor and module cleanup.
__attribute__((weak)) BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason,
                                         LPVOID reserved) {
  (void)instance;
  (void)reason;
  (void)reserved;
  return TRUE;
}

static bool process_attached;

// The C spelling decorates to _DllMainCRTStartup@12 on i386 stdcall.
BOOL WINAPI DllMainCRTStartup(HINSTANCE instance, DWORD reason,
                              LPVOID reserved) {
  if (reason == DLL_PROCESS_ATTACH) {
    if (process_attached || terminated)
      return FALSE;

    __main();
    if (!DllMain(instance, reason, reserved)) {
      // Windows calls the entry point once more with DLL_PROCESS_DETACH after
      // a failed dynamic load. Give the user's DllMain the matching rollback
      // notification here, then make that later system call idempotent.
      (void)DllMain(instance, DLL_PROCESS_DETACH, NULL);
      run_termination_handlers();
      return FALSE;
    }
    process_attached = true;
    return TRUE;
  }

  if (reason == DLL_PROCESS_DETACH) {
    if (!process_attached)
      return TRUE;
    process_attached = false;
    BOOL result = DllMain(instance, reason, reserved);
    run_termination_handlers();
    return result;
  }

  if (!process_attached)
    return TRUE;
  return DllMain(instance, reason, reserved);
}

#else

struct startup_info {
  int new_mode;
};

void __declspec(dllimport) __cdecl __getmainargs(int *, char ***, char ***,
                                                 int, struct startup_info *);

int __cdecl main(int argc, char **argv);

_Noreturn void __cdecl mainCRTStartup(void) {
  struct startup_info info;
  info.new_mode = 0;
  int argc = -1;
  char **argv = NULL;
  char **env = NULL;
  // The legacy CRT's return register is not a status value on all Win95
  // versions. Validate the documented output arguments instead.
  __getmainargs(&argc, &argv, &env, 0, &info);
  if (argc < 0 || argv == NULL)
    ExitProcess(255);
  __main();
  exit(main(argc, argv));
}

#endif
