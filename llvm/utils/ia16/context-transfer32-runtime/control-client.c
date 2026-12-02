// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <x86contextintrin.h>

enum {
  SEL_MONITOR_CODE = 8,
  SEL_MONITOR_DATA = 16,
  SEL_MONITOR_ES = 24,
  SEL_MONITOR_SS = 32,
  CONTROL_READ_ENTRIES = 2
};

extern unsigned char monitor_resume_offset[], monitor_stack_top[];

volatile unsigned long control_cr0_before[CONTROL_READ_ENTRIES];
volatile unsigned long control_cr0_changed[CONTROL_READ_ENTRIES];
volatile unsigned long control_cr0_restored[CONTROL_READ_ENTRIES];
volatile unsigned long control_cr4_before[CONTROL_READ_ENTRIES];
volatile unsigned long control_cr4_changed[CONTROL_READ_ENTRIES];
volatile unsigned control_checkpoint;
volatile unsigned control_bad;
volatile unsigned char control_release;

volatile unsigned control_visits;

[[gnu::noinline]] void control_pause(void) {
  unsigned checkpoint = control_checkpoint;
  while (control_release != checkpoint) {
  }
}

[[noreturn]] static void return_to_monitor(void) {
  x86_context32_t state = {
      .eax = 0,
      .ebx = 0,
      .ecx = 0,
      .edx = 0,
      .esi = 0,
      .edi = 0,
      .ebp = 0,
      .ds = SEL_MONITOR_DATA,
      .es = SEL_MONITOR_ES,
      .fs = 0,
      .gs = 0,
      .eip = (unsigned long)monitor_resume_offset,
      .cs = SEL_MONITOR_CODE,
      .eflags = 2,
      .esp = (unsigned long)monitor_stack_top,
      .ss = SEL_MONITOR_SS};
  x86_context_transfer32(state);
}

[[noreturn]] void client_entry(void) {
  unsigned visit = control_visits++;
  if (visit >= CONTROL_READ_ENTRIES) {
    control_bad = 1;
    return_to_monitor();
  }

  unsigned long cr0_before = x86_read_cr0();
  unsigned long cr4_before = x86_read_cr4();
  control_cr0_before[visit] = cr0_before;
  control_cr4_before[visit] = cr4_before;

  control_checkpoint = visit * 2 + 1;
  control_pause();

  unsigned long cr0_changed = x86_read_cr0();
  unsigned long cr4_changed = x86_read_cr4();
  control_cr0_changed[visit] = cr0_changed;
  control_cr4_changed[visit] = cr4_changed;

  control_checkpoint = visit * 2 + 2;
  control_pause();

  unsigned long cr0_restored = x86_read_cr0();
  control_cr0_restored[visit] = cr0_restored;

  if ((cr0_before & 1u) == 0 || (cr0_changed & 1u) == 0 ||
      (cr0_changed ^ cr0_before) != 0x20u ||
      cr0_restored != cr0_before || cr4_changed != cr4_before)
    control_bad = 1;

  return_to_monitor();
}
