#include <ia16intrin.h>

typedef unsigned short u16;

extern unsigned char __raw_stack_end[] __attribute__((aligned(2)));
extern unsigned short check_entry_state(void);

static __attribute__((noinline)) u16 use_local(volatile u16 *slot) {
  volatile u16 value = 0x369c;
  *slot = value;
  return value;
}

[[noreturn, gnu::section(".text.entry"),
  clang::ia16_raw_entry(__raw_stack_end, IA16_ENTRY_SEGMENT_ZERO,
                        IA16_ENTRY_SEGMENT_ZERO, TEST_CLEAR_DIRECTION,
                        TEST_ENABLE_IF, IA16_ENTRY_NO_CAPTURE)]]
void raw_entry(void) {
  const u16 flags = __ia16_read_flags();
  volatile u16 local[8];
  u16 status = check_entry_state() ? 0x10 : 0x11;
  if ((flags & 0x0400) != (TEST_CLEAR_DIRECTION ? 0 : 0x0400) ||
      (flags & 0x0200) != (TEST_ENABLE_IF ? 0x0200 : 0))
    status = 0x11;

  local[0] = 0x1234;
  if (use_local(&local[1]) != 0x369c || local[0] != 0x1234 ||
      local[1] != 0x369c)
    status = 0x11;

  volatile u16 *old_stack = (volatile u16 *)0x8fe8;
  for (u16 i = 0; i != 12; ++i)
    if (old_stack[i] != (u16)(0xa500 + i * 0x11))
      status = 0x11;

  __builtin_ia16_outb(0xf4, (unsigned char)status);
  for (;;)
    __builtin_ia16_hlt();
}
