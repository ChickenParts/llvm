//===-- crt_startup.c - Windows 95 i386 C startup ------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>

typedef void(__cdecl *initializer)(void);

// lld-link /lldmingw emits a leading -1 and a trailing null in each table.
extern initializer __CTOR_LIST__[];
extern initializer __DTOR_LIST__[];

struct startup_info {
  int new_mode;
};

void __cdecl __declspec(dllimport)
__getmainargs(int *, char ***, char ***, int, struct startup_info *);
_Noreturn void __stdcall __declspec(dllimport) ExitProcess(unsigned);

int __cdecl main(int argc, char **argv);

struct exit_handler {
  initializer run;
  struct exit_handler *next;
};

static struct exit_handler *handlers;
static bool initialized;

static_assert(sizeof(FILE) == 32, "expected Chicago's legacy MSVCRT FILE");
static_assert(offsetof(FILE, _file) == 16,
              "expected Chicago's legacy MSVCRT FILE descriptor offset");

int __cdecl atexit(initializer run) {
  struct exit_handler *handler = malloc(sizeof(*handler));
  if (handler == NULL)
    return -1;
  handler->run = run;
  handler->next = handlers;
  handlers = handler;
  return 0;
}

_Noreturn void __cdecl exit(int status) {
  while (handlers != NULL) {
    struct exit_handler *handler = handlers;
    initializer run = handler->run;
    handlers = handler->next;
    free(handler);
    run();
  }
  for (initializer *dtor = __DTOR_LIST__ + 1; *dtor != NULL; ++dtor)
    (*dtor)();
  fflush(NULL);
  ExitProcess((unsigned)status);
}

// Clang's GNU Windows code may call __main before entering main.
void __cdecl __main(void) {
  if (initialized)
    return;
  initialized = true;
  initializer *first = __CTOR_LIST__ + 1;
  initializer *end = first;
  while (*end != NULL)
    ++end;
  while (end != first)
    (*--end)();
}

_Noreturn void __cdecl mainCRTStartup(void) {
  struct startup_info info;
  info.new_mode = 0;
  int argc = -1;
  char **argv = NULL;
  char **env;
  env = NULL;
  // The legacy CRT's return register is not a status value on all Win95
  // versions. Validate the documented output arguments instead.
  __getmainargs(&argc, &argv, &env, 0, &info);
  if (argc < 0 || argv == NULL)
    ExitProcess(255);
  __main();
  exit(main(argc, argv));
}
