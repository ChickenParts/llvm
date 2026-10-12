/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */

#include <mach.h>

extern int write(int fd, const void *buffer, int count);
extern port_set_name_t PORT_ENABLED;
/* The C underscore maps to the startup object's double-underscore symbol. */
extern void (*_mach_init_routine)(void);

/* Startup-only diagnostic markers, set before main without stdio or syscalls. */
volatile unsigned long nextstep_diag_flag_callback_returned;
volatile unsigned long nextstep_diag_flag_compat_entered;
volatile unsigned long nextstep_diag_flag_compat_returned;
volatile unsigned long nextstep_diag_flag_optional_mach_joined;

static void raw_hex(unsigned long value) {
  static const char digits[] = "0123456789abcdef";
  char output[8];
  int index;

  for (index = 7; index >= 0; --index) {
    output[index] = digits[value & 0xf];
    value >>= 4;
  }
  (void)write(1, output, sizeof(output));
}

#define RAW(message) ((void)write(1, message, sizeof(message) - 1))
#define RAW_VALUE(label, value)                                               \
  do {                                                                         \
    RAW(label);                                                                \
    raw_hex((unsigned long)(value));                                           \
    RAW("\n");                                                                \
  } while (0)

void nextstep_diag_mach_callback_returned(void) {
  nextstep_diag_flag_callback_returned = 1;
}

void nextstep_diag_compat_entered(void) {
  nextstep_diag_flag_compat_entered = 1;
}

void nextstep_diag_compat_returned(void) {
  nextstep_diag_flag_compat_returned = 1;
}

void nextstep_diag_optional_mach_joined(void) {
  nextstep_diag_flag_optional_mach_joined = 1;
}

int main(void) {
  task_t task;

  RAW("diag: state-only main entered\n");
  task = task_self();
  RAW_VALUE("diag: task_self=0x", task);
  RAW_VALUE("diag: PORT_ENABLED=0x", PORT_ENABLED);
  RAW_VALUE("diag: mach_init_routine=0x", _mach_init_routine);
  RAW_VALUE("diag: callback_returned=0x",
            nextstep_diag_flag_callback_returned);
  RAW_VALUE("diag: compat_entered=0x", nextstep_diag_flag_compat_entered);
  RAW_VALUE("diag: compat_returned=0x", nextstep_diag_flag_compat_returned);
  RAW_VALUE("diag: optional_mach_joined=0x",
            nextstep_diag_flag_optional_mach_joined);
  RAW("diag: state-only main returning\n");
  return 0;
}
