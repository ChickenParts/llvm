/* Host-side behavioral test for target-independent lifetime/process logic. */
#include <setjmp.h>
#include <string.h>

static jmp_buf mac68k_test_exit_jump;
static int mac68k_test_shell_status;
static unsigned int mac68k_test_debugger_count;
static unsigned char mac68k_test_debug_message[256];
static unsigned int mac68k_test_fini_count;
static int mac68k_test_order[16];
static unsigned int mac68k_test_order_count;

static void mac68k_test_exit_to_shell(int status) __attribute__((noreturn));
static void mac68k_test_exit_to_shell(int status) {
  mac68k_test_shell_status = status;
  longjmp(mac68k_test_exit_jump, 1);
}

static void mac68k_test_debug_string(const unsigned char *message) {
  unsigned int size = (unsigned int)message[0] + 1u;
  memcpy(mac68k_test_debug_message, message, size);
}

static void mac68k_test_debugger(void) { ++mac68k_test_debugger_count; }

static void mac68k_test_fini_one(void) {
  mac68k_test_order[mac68k_test_order_count++] = 8;
  ++mac68k_test_fini_count;
}

static void mac68k_test_fini_two(void) {
  mac68k_test_order[mac68k_test_order_count++] = 9;
  ++mac68k_test_fini_count;
}

static void (*mac68k_test_fini[])(void) = {
    mac68k_test_fini_one,
    mac68k_test_fini_two,
};

#define MAC68K_CXA_ATEXIT mac68k_test_cxa_atexit
#define MAC68K_CXA_FINALIZE mac68k_test_cxa_finalize
#define MAC68K_CXA_GUARD_ACQUIRE mac68k_test_guard_acquire
#define MAC68K_CXA_GUARD_RELEASE mac68k_test_guard_release
#define MAC68K_CXA_GUARD_ABORT mac68k_test_guard_abort
#define MAC68K_DSO_HANDLE mac68k_test_dso_handle
#define MAC68K_ATEXIT mac68k_test_atexit
#define MAC68K_EXIT mac68k_test_exit
#define MAC68K_IMMEDIATE_EXIT mac68k_test_immediate_exit
#define MAC68K_ABORT mac68k_test_abort
#define MAC68K_ASSERT_FAIL mac68k_test_assert_fail
#define MAC68K_PURE_VIRTUAL mac68k_test_pure_virtual
#define MAC68K_EXIT_STATUS mac68k_test_exit_status
#define MAC68K_ATEXIT_CAPACITY 8u
#define MAC68K_PROCESS_EXIT_TO_SHELL(status) mac68k_test_exit_to_shell(status)
#define MAC68K_PROCESS_DEBUG_STRING(message) mac68k_test_debug_string(message)
#define MAC68K_PROCESS_DEBUGGER() mac68k_test_debugger()
#define MAC68K_FINI_ARRAY_BEGIN() (mac68k_test_fini)
#define MAC68K_FINI_ARRAY_END() (mac68k_test_fini + 2)
#include "../cxxabi.c"

static void record(void *argument) {
  mac68k_test_order[mac68k_test_order_count++] = *(int *)argument;
}

static void record_c_six(void) {
  mac68k_test_order[mac68k_test_order_count++] = 6;
}

static void record_c_seven(void) {
  mac68k_test_order[mac68k_test_order_count++] = 7;
}

int main(void) {
  int one = 1;
  int two = 2;
  int three = 3;
  int five = 5;
  int dso_a;
  int dso_b;
  mac68k_guard guard = 0;

  if (mac68k_test_cxa_atexit(record, &one, &dso_a) != 0 ||
      mac68k_test_cxa_atexit(record, &two, &dso_b) != 0 ||
      mac68k_test_cxa_atexit(record, &three, &dso_a) != 0)
    return 1;

  mac68k_test_cxa_finalize(&dso_a);
  if (mac68k_test_order_count != 2 || mac68k_test_order[0] != 3 ||
      mac68k_test_order[1] != 1)
    return 2;
  mac68k_test_cxa_finalize(0);
  if (mac68k_test_order_count != 3 || mac68k_test_order[2] != 2)
    return 3;
  mac68k_test_cxa_finalize(0);
  if (mac68k_test_order_count != 3)
    return 4;

  if (mac68k_test_guard_acquire(&guard) != 1)
    return 5;
  mac68k_test_guard_abort(&guard);
  if (mac68k_test_guard_acquire(&guard) != 1)
    return 6;
  mac68k_test_guard_release(&guard);
  if (mac68k_test_guard_acquire(&guard) != 0)
    return 7;

  if (mac68k_test_atexit(record_c_six) != 0 ||
      mac68k_test_cxa_atexit(record, &five, &mac68k_test_dso_handle) != 0 ||
      mac68k_test_atexit(record_c_seven) != 0)
    return 8;

  if (setjmp(mac68k_test_exit_jump) == 0)
    mac68k_test_exit(23);
  if (mac68k_test_shell_status != 23 || mac68k_test_exit_status != 23)
    return 9;
  if (mac68k_test_order_count != 8 || mac68k_test_order[3] != 7 ||
      mac68k_test_order[4] != 5 || mac68k_test_order[5] != 6 ||
      mac68k_test_order[6] != 9 || mac68k_test_order[7] != 8)
    return 10;
  if (mac68k_test_fini_count != 2)
    return 11;

  if (setjmp(mac68k_test_exit_jump) == 0)
    mac68k_test_immediate_exit(31);
  if (mac68k_test_shell_status != 31 || mac68k_test_exit_status != 31 ||
      mac68k_test_order_count != 8)
    return 12;

  memset(mac68k_test_debug_message, 0, sizeof(mac68k_test_debug_message));
  if (setjmp(mac68k_test_exit_jump) == 0)
    mac68k_test_assert_fail("value != 0", "unit.c", 42, "check_value");
  if (mac68k_test_shell_status != 1 ||
      strstr((const char *)&mac68k_test_debug_message[1],
             "Assertion failed: value != 0 at unit.c:42 in check_value") == 0)
    return 13;

  if (setjmp(mac68k_test_exit_jump) == 0)
    mac68k_test_abort();
  if (mac68k_test_debugger_count != 1 || mac68k_test_shell_status != 1)
    return 14;

  memset(mac68k_test_debug_message, 0, sizeof(mac68k_test_debug_message));
  if (setjmp(mac68k_test_exit_jump) == 0)
    mac68k_test_pure_virtual();
  if (mac68k_test_shell_status != 1 || mac68k_test_debug_message[0] != 17 ||
      memcmp(&mac68k_test_debug_message[1], "pure virtual call", 17) != 0)
    return 15;

  return 0;
}
