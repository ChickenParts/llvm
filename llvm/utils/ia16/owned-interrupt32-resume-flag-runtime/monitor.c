// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

enum {
  SEL_MONITOR_CODE = 8,
  SEL_MONITOR_DATA = 16,
  SEL_MONITOR_ES = 24,
  SEL_MONITOR_SS = 32,
  SEL_CLIENT_CODE = 40,
  SEL_CLIENT_DATA = 48,
  SEL_CLIENT_SS = 56,
  SEL_PROVIDER_CODE = 64,
  SEL_PROVIDER_DATA = 72,
  SEL_PROVIDER_SS = 80,
  GDT_ENTRIES = 11,
  CLIENT_STACK_SIZE = 1024,
  PROVIDER_STACK_SIZE = 2048,
  PROVIDER_STACK_TOP_SLACK = 16,
  EXPECTED_PROVIDER_ENTRIES = 7,
  EXPECTED_INT31_ENTRIES = 1,
  PROVIDER_STACK_MARK = 0x71c34a9d
};

extern unsigned char client_entry_low[], client_release_low[];
extern unsigned char client_stack_low[];
extern unsigned char int31_gate_low[], int32_gate_low[], preserve_gate_low[];
extern unsigned char debug_gate_low[];
extern unsigned char int21_gate_low[];
extern unsigned char provider_probe_low[], provider_stack_low[];
extern unsigned char provider_stack_top_low[];
extern unsigned char provider_cookie_low[], provider_hits_low[];
extern unsigned char provider_bad_low[], provider_live_flags_low[];
extern unsigned char provider_int31_calls_low[];
extern unsigned char provider_int32_calls_low[], provider_debug_calls_low[];
extern unsigned char provider_preserve_calls_low[];
extern unsigned char provider_execute_breaks_low[], provider_data_breaks_low[];
extern unsigned char provider_stack_offsets_low[];
extern unsigned char provider_stack_values_low[];
extern unsigned char client_code_base_low[], client_data_base_low[];
extern unsigned char client_result_low[];
extern unsigned char monitor_resume_offset[], monitor_stack_top[];

static unsigned char gdt[GDT_ENTRIES * 8] __attribute__((aligned(8)));
static unsigned char idt[0x34 * 8] __attribute__((aligned(8)));
unsigned char monitor_stack[2048]
    __attribute__((aligned(16), section(".monitor_stack")));

static ia16_descriptor_table_t old_gdt, old_idt;
static ia16_mode_segments_t original;
static unsigned old_flags;

#ifdef OWNED32_FAR_ENTRY
extern unsigned char provider_far_hits_low[];
static unsigned char old_pic_master, old_pic_slave;
#endif

static void put_hex(unsigned value, unsigned digits) {
  static const char hex[] = "0123456789abcdef";
  while (digits) {
    --digits;
    __builtin_ia16_outb(0xe9, hex[(value >> (digits * 4)) & 15]);
  }
}

static void put_text(const char *text) {
  while (*text)
    __builtin_ia16_outb(0xe9, *text++);
}

static void write_descriptor(unsigned n, unsigned long base,
                             unsigned long limit, unsigned access,
                             unsigned flags) {
  unsigned char *p = &gdt[n * 8];
  p[0] = limit;
  p[1] = limit >> 8;
  p[2] = base;
  p[3] = base >> 8;
  p[4] = base >> 16;
  p[5] = access;
  p[6] = flags | ((limit >> 16) & 15);
  p[7] = base >> 24;
}

static void write_gate(unsigned vector, unsigned long offset,
                       unsigned selector) {
  unsigned char *p = &idt[vector * 8];
  p[0] = offset;
  p[1] = offset >> 8;
  p[2] = selector;
  p[3] = selector >> 8;
  p[4] = 0;
  p[5] = 0x8e;
  p[6] = offset >> 16;
  p[7] = offset >> 24;
}

[[noreturn]] static void fail(unsigned char code) {
  put_text("RF_GUEST_FAIL ");
  put_hex(code, 2);
  put_text("\r\n");
  __builtin_ia16_outb(0xf4, code);
  for (;;)
    __builtin_ia16_hlt();
}

static volatile unsigned *near_word(unsigned char *offset) {
  return (volatile unsigned *)(unsigned short)offset;
}

static volatile unsigned long *near_dword(unsigned char *offset) {
  return (volatile unsigned long *)(unsigned short)offset;
}

[[noreturn]] static void restore_dos(void) {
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
    fail(4);

#ifdef OWNED32_FAR_ENTRY
  __builtin_ia16_outb(0x21, old_pic_master);
  __builtin_ia16_outb(0xa1, old_pic_slave);
#endif
  __builtin_ia16_outb(0x70, 0);
  __ia16_write_flags(old_flags);
  if ((__ia16_read_flags() & 0x200) != (old_flags & 0x200))
    fail(5);
  if ((__ia16_intcall_ax(0x21, 0x3000) & 255) == 0)
    fail(6);
  put_text("DOS_RECOVERY\r\n");
  __ia16_intcall_ax(0x21, 0x4c00);
  fail(7);
}

[[noreturn]] void monitor_fail(void) { fail(3); }

[[noreturn]] void monitor_resume(void) {
  unsigned hits = *near_word(provider_hits_low);
  unsigned bad = *near_word(provider_bad_low);
  unsigned int31_calls = *near_word(provider_int31_calls_low);
  unsigned int32_calls = *near_word(provider_int32_calls_low);
  unsigned preserve_calls = *near_word(provider_preserve_calls_low);
  unsigned debug_calls = *near_word(provider_debug_calls_low);
  unsigned execute_breaks = *near_word(provider_execute_breaks_low);
  unsigned data_breaks = *near_word(provider_data_breaks_low);
  unsigned client_ok = *near_word(client_result_low);
  unsigned long cookie = *near_dword(provider_cookie_low);
  unsigned long stack_lo = 0x10000UL + (unsigned short)provider_stack_low;
  unsigned long stack_hi = 0x10000UL + (unsigned short)provider_stack_top_low;
  volatile unsigned char *client_guard =
      (volatile unsigned char *)(unsigned short)client_stack_low;
  volatile unsigned char *provider_guard =
      (volatile unsigned char *)(unsigned short)provider_stack_low;

  if (hits != EXPECTED_PROVIDER_ENTRIES ||
      int31_calls != EXPECTED_INT31_ENTRIES || int32_calls != 1 ||
      preserve_calls != 1 ||
      debug_calls != 3 || execute_breaks != 2 || data_breaks != 1 || bad ||
      cookie != 0x388c0decUL || client_guard[0] != 0x3c ||
      client_guard[CLIENT_STACK_SIZE - 1] != 0xa5 ||
      provider_guard[0] != 0x59 || provider_guard[PROVIDER_STACK_SIZE - 1] != 0x95 ||
      monitor_stack[0] != 0x69 || monitor_stack[sizeof(monitor_stack) - 1] != 0x96)
    fail(8);

  for (unsigned i = 0; i < EXPECTED_PROVIDER_ENTRIES; ++i) {
    unsigned long offset =
        near_dword(provider_stack_offsets_low)[i];
    unsigned long value = near_dword(provider_stack_values_low)[i];
    unsigned flags = near_dword(provider_live_flags_low)[i];
    if (offset < stack_lo + 64 || offset >= stack_hi ||
        value != (PROVIDER_STACK_MARK ^ i) || (flags & 0x600u) != 0)
      fail(9);
  }

  if (stack_hi - stack_lo != PROVIDER_STACK_SIZE - PROVIDER_STACK_TOP_SLACK)
    fail(10);

#ifdef OWNED32_FAR_ENTRY
  if (*near_word(provider_far_hits_low) != 4)
    fail(13);
#endif

#ifdef OWNED32_NEGATIVE
  /* The negative lane alters a client-side expected result. The monitor must
   * reject it after all real interrupt and provider-stack checks succeeded. */
  if (client_ok)
    fail(11);
  put_text("NEGATIVE_REJECTED\r\n");
  fail(3);
#else
  if (!client_ok)
    fail(11);
  restore_dos();
#endif
}

[[noreturn]] static void enter_client(void) {
  volatile unsigned char *client_stack =
      (volatile unsigned char *)(unsigned short)client_stack_low;
  volatile unsigned char *provider_guard =
      (volatile unsigned char *)(unsigned short)provider_stack_low;
  client_stack[0] = 0x3c;
  client_stack[CLIENT_STACK_SIZE - 1] = 0xa5;
  provider_guard[0] = 0x59;
  provider_guard[PROVIDER_STACK_SIZE - 1] = 0x95;
  monitor_stack[0] = 0x69;
  monitor_stack[sizeof(monitor_stack) - 1] = 0x96;

  /* Data in the provider segment is inspected through the monitor's real-mode
   * DS using the linker's physical-offset aliases. */
  if (*near_dword(provider_cookie_low) != 0x388c0decUL)
    fail(12);
  *near_word(provider_hits_low) = 0;
  *near_word(provider_bad_low) = 0;
  *near_word(provider_int31_calls_low) = 0;
  *near_word(provider_int32_calls_low) = 0;
  *near_word(provider_preserve_calls_low) = 0;
  *near_word(provider_debug_calls_low) = 0;
  *near_word(provider_execute_breaks_low) = 0;
  *near_word(provider_data_breaks_low) = 0;
  *near_word(client_result_low) = 0;
  *near_dword(client_code_base_low) =
      ((unsigned long)original.cs << 4) + 0x1000UL - 0x10000UL;
  *near_dword(client_data_base_low) =
      ((unsigned long)original.ds << 4) + 0x1000UL - 0x10000UL;

  ia16_context32_t state = {
      .eax = 0,
      .ebx = 0,
      .ecx = 0,
      .edx = 0,
      .esi = 0,
      .edi = 0,
      .ebp = 0,
      .ds = SEL_CLIENT_DATA,
      .es = SEL_CLIENT_DATA,
      .fs = SEL_CLIENT_DATA,
      .gs = SEL_CLIENT_SS,
      .eip = 0x10000UL + (unsigned short)client_entry_low,
      .cs = SEL_CLIENT_CODE,
      .eflags = 2,
      .esp = 0xe000UL + (unsigned short)client_stack_low + 1008,
      .ss = SEL_CLIENT_SS};
  ia16_context_transfer32(state);
}

[[noreturn, gnu::section(".start")]] void _start(void) {
  ia16_descriptor_table_t g, i;
  ia16_mode_segments_t pm = {SEL_MONITOR_CODE, SEL_MONITOR_DATA,
                             SEL_MONITOR_ES, SEL_MONITOR_SS};

  original = __ia16_read_mode_segments();
  old_flags = __ia16_read_flags();
  __builtin_ia16_cli();
#ifdef OWNED32_FAR_ENTRY
  old_pic_master = __builtin_ia16_inb(0x21);
  old_pic_slave = __builtin_ia16_inb(0xa1);
  __builtin_ia16_outb(0x21, 0xff);
  __builtin_ia16_outb(0xa1, 0xff);
#endif
  __builtin_ia16_outb(0x70, 0x80);
  __ia16_sgdt(&old_gdt);
  __ia16_sidt(&old_idt);

  for (unsigned n = 0; n < sizeof(gdt); ++n)
    gdt[n] = 0;
  for (unsigned n = 0; n < sizeof(idt); ++n)
    idt[n] = 0;

  unsigned long client_code_base =
      ((unsigned long)original.cs << 4) + 0x1000UL - 0x10000UL;
  unsigned long client_data_base =
      ((unsigned long)original.ds << 4) + 0x1000UL - 0x10000UL;
  unsigned long client_stack_base = client_data_base + 0x1000UL;
  unsigned long provider_code_base =
      ((unsigned long)original.cs << 4) + 0x8000UL - 0x18000UL;
  unsigned long provider_data_base =
      ((unsigned long)original.ds << 4) + 0x8000UL - 0x18000UL;

  write_descriptor(1, (unsigned long)original.cs << 4, 0xffff, 0x9b, 0);
  write_descriptor(2, (unsigned long)original.ds << 4, 0xffff, 0x93, 0);
  write_descriptor(3, (unsigned long)original.es << 4, 0xffff, 0x93, 0);
  write_descriptor(4, (unsigned long)original.ss << 4, 0xffff, 0x93, 0);
  write_descriptor(5, client_code_base, 0x1ffff, 0x9b, 0x40);
  write_descriptor(6, client_data_base, 0x1ffff, 0x93, 0x40);
  write_descriptor(7, client_stack_base, 0x1ffff, 0x93, 0x40);
  write_descriptor(8, provider_code_base, 0x1ffff, 0x9b, 0x40);
  write_descriptor(9, provider_data_base, 0x1ffff, 0x93, 0x40);
  write_descriptor(10, provider_data_base, 0x1ffff, 0x93, 0x40);

  write_gate(0x31, 0x10000UL + (unsigned short)int31_gate_low,
             SEL_PROVIDER_CODE);
  write_gate(0x32, 0x10000UL + (unsigned short)int32_gate_low,
             SEL_PROVIDER_CODE);
  write_gate(0x33, 0x10000UL + (unsigned short)preserve_gate_low,
             SEL_PROVIDER_CODE);
  write_gate(1, 0x10000UL + (unsigned short)debug_gate_low,
             SEL_PROVIDER_CODE);
  write_gate(0x21, 0x10000UL + (unsigned short)int21_gate_low,
             SEL_PROVIDER_CODE);
  g.limit = sizeof(gdt) - 1;
  g.base = ((unsigned long)original.ds << 4) + (unsigned short)gdt;
  i.limit = sizeof(idt) - 1;
  i.base = ((unsigned long)original.ds << 4) + (unsigned short)idt;
  __ia16_lgdt(&g);
  __ia16_lidt(&i);

  put_text("\r\nOWNED388_READY ");
  put_hex(original.cs, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex(original.ds, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex((unsigned short)provider_probe_low, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex((unsigned short)client_release_low, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex((unsigned short)provider_stack_low, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex((unsigned short)provider_stack_top_low, 4);
  put_text("\r\n");

#ifndef OWNED388_HARDWARE_ONLY
  volatile unsigned char *release =
      (volatile unsigned char *)(unsigned short)client_release_low;
  while (!*release) {
  }
#endif

  __ia16_enter_protected_mode(pm);
  enter_client();
}
