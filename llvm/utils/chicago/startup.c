//===-- startup.c - GNU COFF console startup for Chicago ------------------===//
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

__declspec(dllimport) int __cdecl __getmainargs(int *, char ***, char ***, int,
                                                struct startup_info *);
__declspec(dllimport) _Noreturn void __stdcall ExitProcess(unsigned);

int main(int argc, char **argv);

struct exit_handler {
  initializer run;
  struct exit_handler *next;
};

static struct exit_handler *handlers;
static bool initialized;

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

// Clang also emits a call to __main from GNU Windows main functions.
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
  struct startup_info info = {0};
  int argc;
  char **argv;
  char **env;
  if (__getmainargs(&argc, &argv, &env, 0, &info) != 0)
    ExitProcess(255);
  __main();
  exit(main(argc, argv));
}
