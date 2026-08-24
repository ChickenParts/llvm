/*
 * Minimal single-process Itanium C++ ABI support for classic 68K Macintosh
 * applications. This deliberately implements only static-object lifetime and
 * local-static guards; exceptions, RTTI runtime services, and dynamic loading
 * remain outside the bootstrap runtime.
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
#ifndef MAC68K_ATEXIT_CAPACITY
#define MAC68K_ATEXIT_CAPACITY 64u
#endif

typedef void (*mac68k_destructor)(void *);
typedef unsigned long long mac68k_guard;

struct mac68k_atexit_entry {
  mac68k_destructor function;
  void *argument;
  void *dso;
};

static struct mac68k_atexit_entry
    mac68k_atexit_entries[MAC68K_ATEXIT_CAPACITY];
static unsigned int mac68k_atexit_count;

void *MAC68K_DSO_HANDLE = &MAC68K_DSO_HANDLE;

int MAC68K_CXA_ATEXIT(mac68k_destructor function, void *argument, void *dso) {
  struct mac68k_atexit_entry *entry;

  if (function == 0 || mac68k_atexit_count == MAC68K_ATEXIT_CAPACITY)
    return -1;

  entry = &mac68k_atexit_entries[mac68k_atexit_count++];
  entry->function = function;
  entry->argument = argument;
  entry->dso = dso;
  return 0;
}

void MAC68K_CXA_FINALIZE(void *dso) {
  unsigned int index = mac68k_atexit_count;

  while (index != 0) {
    struct mac68k_atexit_entry *entry = &mac68k_atexit_entries[--index];
    mac68k_destructor function = entry->function;

    if (function == 0 || (dso != 0 && entry->dso != dso))
      continue;

    /* Clear first so a reentrant finalize cannot call the destructor twice. */
    entry->function = 0;
    function(entry->argument);
  }

  while (mac68k_atexit_count != 0 &&
         mac68k_atexit_entries[mac68k_atexit_count - 1].function == 0)
    --mac68k_atexit_count;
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
