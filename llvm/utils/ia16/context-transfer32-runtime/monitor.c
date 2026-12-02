// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

extern unsigned char client_entry_low[], client_handler_low[],
    monitor_stack_top[];
#ifdef IA16_TRANSFER_INT31
#define CLIENT_VECTOR 0x31
#else
#define CLIENT_VECTOR 3
#endif
#ifdef IA16_TRANSFER_CONTROL_READS
volatile unsigned char control_start;
extern volatile unsigned control_bad_low, control_visits_low;
static void wait_for_control_start(unsigned ds) {
  static const char ready[] = "CONTROL_READY ";
  static const char hex[] = "0123456789abcdef";
  for (unsigned n = 0; n < sizeof(ready) - 1; ++n)
    __builtin_ia16_outb(0xe9, ready[n]);
  for (unsigned n = 4; n != 0; --n)
    __builtin_ia16_outb(0xe9, hex[(ds >> ((n - 1) * 4)) & 15]);
  __builtin_ia16_outb(0xe9, '\n');
  while (!control_start) {
  }
}
#endif
#ifdef IA16_TRANSFER_LDT
#define LDT_GDT_SELECTOR 56
#define LDT_ALIAS_DELTA 0x1000UL
static struct {
  unsigned char before[8];
  unsigned char entries[64];
  unsigned char after[8];
} gdt_storage __attribute__((aligned(8)));
#define gdt gdt_storage.entries
static struct {
  unsigned char before[8];
  unsigned char entries[16];
  unsigned char after[8];
} ldt_storage __attribute__((aligned(8)));
extern volatile unsigned long ldt_probe_low[], ldt_result_low[];
extern volatile unsigned char ldt_stack_low[];
static unsigned short prior_ldtr;
#else
static unsigned char gdt[56];
#endif
static unsigned char idt[(CLIENT_VECTOR + 1) * 8];
static unsigned char client_stack[1024] __attribute__((aligned(16)));
unsigned char monitor_stack[2048] __attribute__((aligned(16)));
static volatile unsigned visits;
static ia16_descriptor_table_t old_gdt, old_idt;
static ia16_mode_segments_t original;
static unsigned short old_flags;
[[noreturn]] void monitor_fail(void);

static void write_descriptor(unsigned char *table, unsigned n,
                             unsigned long base, unsigned long limit,
                             unsigned access, unsigned flags) {
  unsigned char *p = &table[n * 8];
  p[0] = limit;
  p[1] = limit >> 8;
  p[2] = base;
  p[3] = base >> 8;
  p[4] = base >> 16;
  p[5] = access;
  p[6] = flags | ((limit >> 16) & 15);
  p[7] = base >> 24;
}
static void descriptor(unsigned n, unsigned long base, unsigned long limit,
                       unsigned access, unsigned flags) {
  write_descriptor(gdt, n, base, limit, access, flags);
}
#ifdef IA16_TRANSFER_LDT
static int descriptor_matches(unsigned char *table, unsigned n,
                              unsigned long base, unsigned long limit,
                              unsigned access, unsigned flags) {
  unsigned char expected[8];
  write_descriptor(expected, 0, base, limit, access, flags);
  for (unsigned i = 0; i < sizeof(expected); ++i)
    if (table[n * 8 + i] != expected[i])
      return 0;
  return 1;
}
#endif
static void gate(unsigned n, unsigned long offset, unsigned cs) {
  unsigned char *p = &idt[n * 8];
  p[0] = offset;
  p[1] = offset >> 8;
  p[2] = cs;
  p[3] = cs >> 8;
  p[4] = 0;
  p[5] = 0x8e;
  p[6] = offset >> 16;
  p[7] = offset >> 24;
}
[[noreturn]] static void enter_client(void) {
  client_stack[0] = 0x3c;
  client_stack[1023] = 0xa5;
#ifdef IA16_TRANSFER_LDT
  *ldt_probe_low = 0x11223344UL;
  *ldt_result_low = 0;
  ldt_stack_low[0] = 0x3c;
  ldt_stack_low[1023] = 0xa5;
#endif
#ifdef IA16_TRANSFER_NEGATIVE
  ia16_context32_t state = {.eax = 0x12345679UL,
#else
  ia16_context32_t state = {.eax = 0x12345678UL,
#endif
                            .ebx = 0x23456789UL,
                            .ecx = 0x3456789aUL,
                            .edx = 0x456789abUL,
                            .esi = 0x56789abcUL,
                            .edi = 0x6789abcdUL,
                            .ebp = 0x789abcdeUL,
                            .ds = 48,
                            .es = 48,
                            .fs = 0,
                            .gs = 0,
                            .eip = 0x10000UL + (unsigned short)client_entry_low,
                            .cs = 40,
                            .eflags = 0x47,
                            .esp = 0x10000UL +
                                   (unsigned short)(client_stack + 1008),
                            .ss = 48};
  ia16_context_transfer32(state);
}
[[noreturn]] void monitor_fail(void) {
  __builtin_ia16_outb(0xf4, 3);
  for (;;)
    __builtin_ia16_hlt();
}
[[noreturn]] void monitor_resume(void) {
#ifdef IA16_TRANSFER_CONTROL_READS
  if (control_bad_low || control_visits_low != visits + 1)
    monitor_fail();
#endif
  if (client_stack[0] != 0x3c || client_stack[1023] != 0xa5 ||
      monitor_stack[0] != 0x69 || monitor_stack[2047] != 0x96)
    __builtin_ia16_outb(0xf4, 1);
#ifdef IA16_TRANSFER_LDT
  if (prior_ldtr != 0 || __ia16_sldt() != LDT_GDT_SELECTOR ||
      *ldt_probe_low != 0x2468ace0UL || *ldt_result_low != 1 ||
      ldt_stack_low[0] != 0x3c || ldt_stack_low[1023] != 0xa5 ||
      !descriptor_matches(ldt_storage.entries, 1,
                          ((unsigned long)original.ds << 4) - 0x10000UL +
                              LDT_ALIAS_DELTA,
                          0x1ffff, 0x93, 0x40) ||
      !descriptor_matches(gdt, 7,
                          ((unsigned long)original.ds << 4) +
                              (unsigned short)ldt_storage.entries,
                          sizeof(ldt_storage.entries) - 1, 0x82, 0))
    monitor_fail();
  for (unsigned n = 0; n < sizeof(gdt_storage.before); ++n)
    if (gdt_storage.before[n] != 0x69 || gdt_storage.after[n] != 0x96 ||
        ldt_storage.before[n] != 0x69 || ldt_storage.after[n] != 0x96)
      monitor_fail();
#endif
  if (++visits < 2)
    enter_client();
#ifdef IA16_TRANSFER_LDT
  /* DOS entered with LDTR null, so restore that state before replacing GDT. */
  __ia16_lldt(0);
  if (__ia16_sldt() != prior_ldtr)
    monitor_fail();
#endif
  __ia16_leave_protected_mode(original);
  __ia16_lgdt(&old_gdt);
  __ia16_lidt(&old_idt);
  ia16_descriptor_table_t check_gdt, check_idt;
  __ia16_sgdt(&check_gdt);
  __ia16_sidt(&check_idt);
  ia16_mode_segments_t restored = __ia16_read_mode_segments();
  if (check_gdt.base != old_gdt.base || check_gdt.limit != old_gdt.limit ||
      check_idt.base != old_idt.base || check_idt.limit != old_idt.limit ||
      restored.cs != original.cs || restored.ds != original.ds ||
      restored.es != original.es || restored.ss != original.ss)
    __builtin_ia16_outb(0xf4, 4);
  __builtin_ia16_outb(0x70, 0);
  __ia16_write_flags(old_flags);
  if ((__ia16_read_flags() & 0x200) != (old_flags & 0x200))
    __builtin_ia16_outb(0xf4, 5);
  if ((__ia16_intcall_ax(0x21, 0x3000) & 255) == 0)
    __builtin_ia16_outb(0xf4, 2);
  __ia16_intcall_ax(0x21, 0x4c00); /* DOS terminates the client normally. */
  __builtin_ia16_outb(0xf4, 7);
  for (;;)
    __builtin_ia16_hlt();
}
[[noreturn, gnu::section(".start")]] void _start(void) {
  ia16_descriptor_table_t g, i;
  ia16_mode_segments_t pm = {8, 16, 24, 32};
  original = __ia16_read_mode_segments();
  visits = 0;
  for (unsigned n = 0; n < sizeof(gdt); ++n)
    gdt[n] = 0;
  for (unsigned n = 0; n < sizeof(idt); ++n)
    idt[n] = 0;
#ifdef IA16_TRANSFER_LDT
  for (unsigned n = 0; n < sizeof(gdt_storage.before); ++n) {
    gdt_storage.before[n] = 0x69;
    gdt_storage.after[n] = 0x96;
  }
  for (unsigned n = 0; n < sizeof(ldt_storage.entries); ++n)
    ldt_storage.entries[n] = 0;
  for (unsigned n = 0; n < sizeof(ldt_storage.before); ++n) {
    ldt_storage.before[n] = 0x69;
    ldt_storage.after[n] = 0x96;
  }
#endif
  monitor_stack[0] = 0x69;
  monitor_stack[2047] = 0x96;
  old_flags = __ia16_read_flags();
  __builtin_ia16_cli();
  __builtin_ia16_outb(0x70, 0x80);
  __ia16_sgdt(&old_gdt);
  __ia16_sidt(&old_idt);
  descriptor(1, (unsigned long)original.cs << 4, 0xffff, 0x9b, 0);
  descriptor(2, (unsigned long)original.ds << 4, 0xffff, 0x93, 0);
  descriptor(3, (unsigned long)original.es << 4, 0xffff, 0x93, 0);
  descriptor(4, (unsigned long)original.ss << 4, 0xffff, 0x93, 0);
  descriptor(5, ((unsigned long)original.cs << 4) - 0x10000UL, 0x1ffff, 0x9b,
             0x40);
  descriptor(6, ((unsigned long)original.ds << 4) - 0x10000UL, 0x1ffff, 0x93,
             0x40);
#ifdef IA16_TRANSFER_LDT
  /* Set the data descriptor's accessed bit before loading it. */
  write_descriptor(ldt_storage.entries, 1,
                   ((unsigned long)original.ds << 4) - 0x10000UL +
                       LDT_ALIAS_DELTA,
                   0x1ffff,
                   0x93, 0x40);
  descriptor(7, ((unsigned long)original.ds << 4) +
                    (unsigned short)ldt_storage.entries,
             sizeof(ldt_storage.entries) - 1, 0x82, 0);
#endif
#ifndef IA16_TRANSFER_CONTROL_READS
  gate(CLIENT_VECTOR, 0x10000UL + (unsigned short)client_handler_low, 40);
#endif
  g.limit = sizeof(gdt) - 1;
  g.base = ((unsigned long)original.ds << 4) + (unsigned short)gdt;
  i.limit = sizeof(idt) - 1;
  i.base = ((unsigned long)original.ds << 4) + (unsigned short)idt;
  __ia16_lgdt(&g);
  __ia16_lidt(&i);
  __ia16_enter_protected_mode(pm);
#ifdef IA16_TRANSFER_LDT
  /* This disposable DOS fixture only accepts the architectural null prior LDTR. */
  prior_ldtr = __ia16_sldt();
  if (prior_ldtr != 0)
    monitor_fail();
  __ia16_lldt(LDT_GDT_SELECTOR);
  if (__ia16_sldt() != LDT_GDT_SELECTOR)
    monitor_fail();
#endif
#ifdef IA16_TRANSFER_CONTROL_READS
  wait_for_control_start(original.ds);
#endif
  enter_client();
}
