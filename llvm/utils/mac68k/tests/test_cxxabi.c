/* Host-side behavioral test for the target-independent registry logic. */
#define MAC68K_CXA_ATEXIT mac68k_test_cxa_atexit
#define MAC68K_CXA_FINALIZE mac68k_test_cxa_finalize
#define MAC68K_CXA_GUARD_ACQUIRE mac68k_test_guard_acquire
#define MAC68K_CXA_GUARD_RELEASE mac68k_test_guard_release
#define MAC68K_CXA_GUARD_ABORT mac68k_test_guard_abort
#define MAC68K_DSO_HANDLE mac68k_test_dso_handle
#define MAC68K_ATEXIT_CAPACITY 4u
#include "../cxxabi.c"

static int order[4];
static unsigned int order_count;

static void record(void *argument) {
  order[order_count++] = *(int *)argument;
}

int main(void) {
  int one = 1;
  int two = 2;
  int three = 3;
  int dso_a;
  int dso_b;
  mac68k_guard guard = 0;

  if (mac68k_test_cxa_atexit(record, &one, &dso_a) != 0 ||
      mac68k_test_cxa_atexit(record, &two, &dso_b) != 0 ||
      mac68k_test_cxa_atexit(record, &three, &dso_a) != 0)
    return 1;

  mac68k_test_cxa_finalize(&dso_a);
  if (order_count != 2 || order[0] != 3 || order[1] != 1)
    return 2;
  mac68k_test_cxa_finalize(0);
  if (order_count != 3 || order[2] != 2)
    return 3;
  mac68k_test_cxa_finalize(0);
  if (order_count != 3)
    return 4;

  if (mac68k_test_guard_acquire(&guard) != 1)
    return 5;
  mac68k_test_guard_abort(&guard);
  if (mac68k_test_guard_acquire(&guard) != 1)
    return 6;
  mac68k_test_guard_release(&guard);
  if (mac68k_test_guard_acquire(&guard) != 0)
    return 7;

  return 0;
}
