// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <unwind.h>
#include <windows.h>

// Mirror libunwind's private SJLJ function-context prefix. This component test
// registers real frames in the unwinder, then exercises the search phase
// without installing a landing pad or requiring libc++abi.
struct _Unwind_FunctionContext {
  struct _Unwind_FunctionContext *prev;
  int resumeLocation;
  unsigned resumeParameters[4];
  _Unwind_Personality_Fn personality;
  uintptr_t lsda;
  void *jbuf[5];
};

struct worker_state {
  unsigned tag;
  unsigned visited;
};

static _Atomic unsigned ready;
static HANDLE start;

static _Unwind_Reason_Code personality(
    int version, _Unwind_Action actions, _Unwind_Exception_Class exceptionClass,
    struct _Unwind_Exception *exceptionObject, struct _Unwind_Context *context) {
  (void)exceptionObject;
  struct worker_state *state =
      (struct worker_state *)_Unwind_GetLanguageSpecificData(context);
  if (version != 1 || actions != _UA_SEARCH_PHASE ||
      exceptionClass != state->tag)
    return _URC_FATAL_PHASE1_ERROR;
  ++state->visited;
  return _URC_CONTINUE_UNWIND;
}

static int search(struct worker_state *state, unsigned expected) {
  struct _Unwind_Exception exception = {0};
  exception.exception_class = state->tag;
  state->visited = 0;
  return _Unwind_SjLj_RaiseException(&exception) == _URC_END_OF_STACK &&
         state->visited == expected;
}

static DWORD WINAPI worker(void *argument) {
  struct worker_state state = {(unsigned)(uintptr_t)argument, 0};
  struct _Unwind_FunctionContext first = {0}, second = {0};
  first.personality = second.personality = personality;
  first.lsda = second.lsda = (uintptr_t)&state;
  SetLastError(1234);
  _Unwind_SjLj_Register((_Unwind_FunctionContext_t)&first);
  _Unwind_SjLj_Register((_Unwind_FunctionContext_t)&second);
  DWORD saved_error = GetLastError();
  atomic_fetch_add(&ready, 1);
  if (saved_error != 1234)
    return 11;
  if (WaitForSingleObject(start, INFINITE) != WAIT_OBJECT_0)
    return 12;
  if (!search(&state, 2))
    return 13;
  _Unwind_SjLj_Unregister((_Unwind_FunctionContext_t)&second);
  if (!search(&state, 1))
    return 14;
  _Unwind_SjLj_Unregister((_Unwind_FunctionContext_t)&first);
  if (!search(&state, 0))
    return 15;
  return 0;
}

int main(void) {
  start = CreateEventA(NULL, TRUE, FALSE, NULL);
  if (!start)
    return 1;
  HANDLE threads[] = {
      CreateThread(NULL, 0, worker, (void *)(uintptr_t)11, 0, NULL),
      CreateThread(NULL, 0, worker, (void *)(uintptr_t)22, 0, NULL)};
  if (!threads[0] || !threads[1])
    return 2;
  while (atomic_load(&ready) != 2)
    Sleep(1);
  // A third, unregistered thread must observe no function contexts while
  // both worker stacks remain registered.
  struct worker_state main_state = {33, 0};
  if (!search(&main_state, 0) || !SetEvent(start))
    return 3;
  for (unsigned i = 0; i < 2; ++i) {
    DWORD result;
    if (WaitForSingleObject(threads[i], INFINITE) != WAIT_OBJECT_0 ||
        !GetExitCodeThread(threads[i], &result) || result)
      return 4;
    CloseHandle(threads[i]);
  }
  CloseHandle(start);
  if (!search(&main_state, 0))
    return 5;
  printf("WIN95_SJLJ_TLS_OK 37\n");
  return 37;
}
