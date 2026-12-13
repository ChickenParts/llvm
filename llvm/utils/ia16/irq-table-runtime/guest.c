// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>
extern void prior(void), invoke_slots(void);
extern volatile unsigned seen[10], outer_words[7], outer_segments[2], outer_flags;
extern volatile unsigned pool_seen[2];
static unsigned pool_segment, pool_top;
static unsigned long old_target;
static volatile unsigned selected;
static volatile unsigned char pool[128];
static const unsigned input[] = {
  0xa1a1, 0xb2b2, 0xc3c3, 0xd4d4, 0x5151, 0x6161, 0xb5b5, 0x4567, 0x5678
};

static void service(unsigned slot, ia16_saved_registers_ptr_t regs,
                    ia16_interrupt_frame_ptr_t frame) {
  selected |= 1u << slot;
  ia16_chain_irq_on_stack(old_target, pool_segment, pool_top, regs, frame->flags);
}
[[clang::ia16_irq_table(3, service)]] void table(void) {}

typedef volatile unsigned long __attribute__((address_space(3))) *ivt_pointer;
static ivt_pointer vector(unsigned ivt_index) {
  return (ivt_pointer)__builtin_ia16_mkfp(0, ivt_index * 4);
}
static __attribute__((noreturn)) void finish(unsigned result) {
  for (const char *p = result ? "ISSUE431_FAIL\n" : "ISSUE431_PASS\n"; *p; ++p)
    __builtin_ia16_outb(0xe9, *p);
  __builtin_ia16_outb(0xf4, result);
  for (;;)
    __builtin_ia16_hlt();
}
__attribute__((section(".start"), noreturn)) void _start(void) {
  unsigned cs = __builtin_ia16_read_cs();
  old_target = __builtin_ia16_mkfp(cs, (unsigned short)prior);
  pool_segment = cs + 1;
  pool_top = (unsigned short)pool + sizeof(pool) - 16;
  for (unsigned i = 0; i < sizeof(pool); ++i)
    pool[i] = 0x69;

  __builtin_ia16_cli();
  unsigned long old60 = *vector(0x60), old62 = *vector(0x62);
  *vector(0x60) = ia16_irq_table_entry(cs, table, 0);
  *vector(0x62) = ia16_irq_table_entry(cs, table, 2);
  invoke_slots();
  *vector(0x60) = old60;
  *vector(0x62) = old62;

  if (selected != 5 || pool_seen[0] != pool_segment ||
      pool_seen[1] != pool_top - 10)
    finish(1);
  for (unsigned i = 0; i < 9; ++i)
    if (seen[i] != input[i])
      finish(2);
  for (unsigned i = 0; i < 7; ++i)
    if (outer_words[i] != input[i])
      finish(3);
  if ((seen[9] & 0x701) != 0x401 || (outer_flags & 0x401) != 0x401 ||
      outer_segments[0] != input[7] || outer_segments[1] != input[8])
    finish(4);
  for (unsigned i = 0; i < sizeof(pool) - 18; ++i)
    if (pool[i] != 0x69)
      finish(5);

  // Only IRQ0 is unmasked. The actual PIC entry tags the omitted middle
  // slot. IF becomes set on the interrupted frame but remains clear in the ISR.
  unsigned char mask = __builtin_ia16_inb(0x21);
  unsigned long old8 = *vector(8);
  *vector(8) = ia16_irq_table_entry(cs, table, 1);
  __builtin_ia16_outb(0x21, 0xfe);
  __builtin_ia16_sti();
  while (!(selected & 2))
    __builtin_ia16_hlt();
  __builtin_ia16_cli();
  __builtin_ia16_outb(0x21, mask);
  *vector(8) = old8;
  if (selected != 7 || pool_seen[0] != pool_segment ||
      pool_seen[1] != pool_top - 10 || seen[9] & 0x300)
    finish(6);
  finish(0);
}
