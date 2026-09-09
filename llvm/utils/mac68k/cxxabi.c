/*
 * Minimal single-process C/C++ runtime support for classic 68K Macintosh
 * applications. This implements static-object lifetime, local-static guards,
 * normal process termination, assertions, and pure-virtual diagnostics.
 * Exceptions, RTTI runtime services, and dynamic loading remain outside the
 * bootstrap runtime.
 */

#ifndef MAC68K_CXA_ATEXIT
#define MAC68K_CXA_ATEXIT __cxa_atexit
#endif
#ifndef MAC68K_CXA_FINALIZE
#define MAC68K_CXA_FINALIZE __cxa_finalize
#endif
#ifndef MAC68K_CXA_GUARD_ACQUIRE
#define MAC68K_CXA_GUARD_ACQUIRE __cxa_guard_acquire
#endif
#ifndef MAC68K_CXA_GUARD_RELEASE
#define MAC68K_CXA_GUARD_RELEASE __cxa_guard_release
#endif
#ifndef MAC68K_CXA_GUARD_ABORT
#define MAC68K_CXA_GUARD_ABORT __cxa_guard_abort
#endif
#ifndef MAC68K_DSO_HANDLE
#define MAC68K_DSO_HANDLE __dso_handle
#endif
#ifndef MAC68K_ATEXIT
#define MAC68K_ATEXIT atexit
#endif
#ifndef MAC68K_EXIT
#define MAC68K_EXIT exit
#endif
#ifndef MAC68K_IMMEDIATE_EXIT
#define MAC68K_IMMEDIATE_EXIT _Exit
#endif
#ifndef MAC68K_ABORT
#define MAC68K_ABORT abort
#endif
#ifndef MAC68K_ASSERT_FAIL
#define MAC68K_ASSERT_FAIL __mac68k_assert_fail
#endif
#ifndef MAC68K_PURE_VIRTUAL
#define MAC68K_PURE_VIRTUAL __cxa_pure_virtual
#endif
#ifndef MAC68K_EXIT_STATUS
#define MAC68K_EXIT_STATUS __mac68k_exit_status
#endif
#ifndef MAC68K_ATEXIT_CAPACITY
#define MAC68K_ATEXIT_CAPACITY 64u
#endif

#ifndef MAC68K_PROCESS_EXIT_TO_SHELL
#include "MacTraps.h"
#define MAC68K_PROCESS_EXIT_TO_SHELL(status)                                 \
  do {                                                                       \
    (void)(status);                                                          \
    MacExitToShell();                                                        \
  } while (0)
#define MAC68K_PROCESS_DEBUG_STRING(message) DebugStr(message)
#define MAC68K_PROCESS_DEBUGGER() Debugger()
#endif

#ifndef MAC68K_FINI_ARRAY_BEGIN
extern void (*__mac68k_fini_array_start[])(void);
#define MAC68K_FINI_ARRAY_BEGIN() (__mac68k_fini_array_start)
#endif
#ifndef MAC68K_FINI_ARRAY_END
extern void (*__mac68k_fini_array_end[])(void);
#define MAC68K_FINI_ARRAY_END() (__mac68k_fini_array_end)
#endif

#define MAC68K_NORETURN __attribute__((__noreturn__))
#define MAC68K_EXIT_FAILURE 1

typedef void (*mac68k_destructor)(void *);
typedef void (*mac68k_atexit_function)(void);
typedef unsigned long long mac68k_guard;

enum mac68k_atexit_kind {
  MAC68K_ATEXIT_EMPTY,
  MAC68K_ATEXIT_CXX,
  MAC68K_ATEXIT_C,
};

struct mac68k_atexit_entry {
  enum mac68k_atexit_kind kind;
  union {
    mac68k_destructor cxx;
    mac68k_atexit_function c;
  } function;
  void *argument;
  void *dso;
};

static struct mac68k_atexit_entry
    mac68k_atexit_entries[MAC68K_ATEXIT_CAPACITY];
static unsigned int mac68k_atexit_count;
static unsigned char mac68k_exit_started;
static unsigned char mac68k_assert_message[256];

void *MAC68K_DSO_HANDLE = &MAC68K_DSO_HANDLE;
volatile int MAC68K_EXIT_STATUS;

static struct mac68k_atexit_entry *mac68k_allocate_atexit_entry(void) {
  struct mac68k_atexit_entry *entry;

  if (mac68k_atexit_count == MAC68K_ATEXIT_CAPACITY)
    return 0;
  entry = &mac68k_atexit_entries[mac68k_atexit_count++];
  entry->kind = MAC68K_ATEXIT_EMPTY;
  entry->argument = 0;
  entry->dso = 0;
  return entry;
}

int MAC68K_CXA_ATEXIT(mac68k_destructor function, void *argument, void *dso) {
  struct mac68k_atexit_entry *entry;

  if (function == 0)
    return -1;
  entry = mac68k_allocate_atexit_entry();
  if (entry == 0)
    return -1;
  entry->kind = MAC68K_ATEXIT_CXX;
  entry->function.cxx = function;
  entry->argument = argument;
  entry->dso = dso;
  return 0;
}

int MAC68K_ATEXIT(mac68k_atexit_function function) {
  struct mac68k_atexit_entry *entry;

  if (function == 0)
    return -1;
  entry = mac68k_allocate_atexit_entry();
  if (entry == 0)
    return -1;
  entry->kind = MAC68K_ATEXIT_C;
  entry->function.c = function;
  entry->dso = &MAC68K_DSO_HANDLE;
  return 0;
}

void MAC68K_CXA_FINALIZE(void *dso) {
  for (;;) {
    unsigned int index = mac68k_atexit_count;
    struct mac68k_atexit_entry saved;
    int found = 0;

    while (index != 0) {
      struct mac68k_atexit_entry *entry =
          &mac68k_atexit_entries[--index];

      if (entry->kind == MAC68K_ATEXIT_EMPTY ||
          (dso != 0 && entry->dso != dso))
        continue;

      saved = *entry;
      entry->kind = MAC68K_ATEXIT_EMPTY;
      while (mac68k_atexit_count != 0 &&
             mac68k_atexit_entries[mac68k_atexit_count - 1].kind ==
                 MAC68K_ATEXIT_EMPTY)
        --mac68k_atexit_count;
      found = 1;
      break;
    }

    if (!found)
      return;
    if (saved.kind == MAC68K_ATEXIT_CXX)
      saved.function.cxx(saved.argument);
    else
      saved.function.c();
  }
}

int MAC68K_CXA_GUARD_ACQUIRE(mac68k_guard *guard) {
  unsigned char *bytes = (unsigned char *)guard;

  if (bytes[0] != 0)
    return 0;

  /* Classic applications are single-threaded. A second acquisition while the
   * initializer byte is set is recursive initialization, which is undefined;
   * report no ownership rather than corrupting the object. */
  if (bytes[1] != 0)
    return 0;

  bytes[1] = 1;
  return 1;
}

void MAC68K_CXA_GUARD_RELEASE(mac68k_guard *guard) {
  unsigned char *bytes = (unsigned char *)guard;
  bytes[0] = 1;
  bytes[1] = 0;
}

void MAC68K_CXA_GUARD_ABORT(mac68k_guard *guard) {
  ((unsigned char *)guard)[1] = 0;
}

MAC68K_NORETURN void MAC68K_IMMEDIATE_EXIT(int status) {
  MAC68K_EXIT_STATUS = status;
  MAC68K_PROCESS_EXIT_TO_SHELL(status);
  __builtin_unreachable();
}

MAC68K_NORETURN void MAC68K_EXIT(int status) {
  void (**cursor)(void);
  void (**begin)(void);

  MAC68K_EXIT_STATUS = status;
  if (mac68k_exit_started)
    MAC68K_IMMEDIATE_EXIT(status);
  mac68k_exit_started = 1;

  MAC68K_CXA_FINALIZE(0);
  begin = MAC68K_FINI_ARRAY_BEGIN();
  cursor = MAC68K_FINI_ARRAY_END();
  while (cursor != begin) {
    void (*function)(void) = *--cursor;
    if (function != 0)
      function();
  }

  MAC68K_IMMEDIATE_EXIT(status);
}

MAC68K_NORETURN void MAC68K_ABORT(void) {
  MAC68K_PROCESS_DEBUGGER();
  MAC68K_IMMEDIATE_EXIT(MAC68K_EXIT_FAILURE);
}

static void mac68k_assert_append_character(unsigned char character) {
  unsigned int length = mac68k_assert_message[0];

  if (length == 255)
    return;
  mac68k_assert_message[length + 1] = character;
  mac68k_assert_message[0] = (unsigned char)(length + 1);
}

static void mac68k_assert_append_text(const char *text) {
  if (text == 0)
    return;
  while (*text != '\0')
    mac68k_assert_append_character((unsigned char)*text++);
}

static void mac68k_assert_append_unsigned(unsigned int value) {
  unsigned char digits[10];
  unsigned int count = 0;

  do {
    digits[count++] = (unsigned char)('0' + value % 10u);
    value /= 10u;
  } while (value != 0 && count != sizeof(digits));
  while (count != 0)
    mac68k_assert_append_character(digits[--count]);
}

MAC68K_NORETURN void MAC68K_ASSERT_FAIL(const char *expression,
                                        const char *file, unsigned int line,
                                        const char *function) {
  mac68k_assert_message[0] = 0;
  mac68k_assert_append_text("Assertion failed: ");
  mac68k_assert_append_text(expression);
  mac68k_assert_append_text(" at ");
  mac68k_assert_append_text(file);
  mac68k_assert_append_character(':');
  mac68k_assert_append_unsigned(line);
  if (function != 0 && *function != '\0') {
    mac68k_assert_append_text(" in ");
    mac68k_assert_append_text(function);
  }
  MAC68K_PROCESS_DEBUG_STRING(mac68k_assert_message);
  MAC68K_IMMEDIATE_EXIT(MAC68K_EXIT_FAILURE);
}

MAC68K_NORETURN void MAC68K_PURE_VIRTUAL(void) {
  static const unsigned char message[] = {
      17, 'p', 'u', 'r', 'e', ' ', 'v', 'i', 'r', 't',
      'u', 'a', 'l', ' ', 'c', 'a', 'l', 'l'};

  MAC68K_PROCESS_DEBUG_STRING(message);
  MAC68K_IMMEDIATE_EXIT(MAC68K_EXIT_FAILURE);
}

#undef MAC68K_EXIT_FAILURE
#undef MAC68K_NORETURN

/* Keep the compiler-runtime integer and floating modules independently
 * testable while compiling them into the existing language-runtime object.
 * This preserves the installed three-object contract and source fallback. */
#include "int64.c"
#include "bitops.c"
#include "fpconv.c"
#define MAC68K_EXTENDED_RUNTIME_IMPLEMENTATION
#include "__mac68k_extended_runtime.h"
#undef MAC68K_EXTENDED_RUNTIME_IMPLEMENTATION
#include "fpcompare.c"
#include "fparith.c"
#define MAC68K_BUILTINS_ABORT() MAC68K_ABORT()
#include "overflow.c"
#undef MAC68K_BUILTINS_ABORT
