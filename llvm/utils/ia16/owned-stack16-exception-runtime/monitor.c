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
  GDT_ENTRIES = 15,
  CLIENT_STACK_SIZE = 1024,
  PROVIDER_STACK_SIZE = 2048,
  PROVIDER_STACK_TOP_SLACK = 16,
  EXPECTED_EXCEPTION_ENTRIES = 3,
  EXPECTED_PROVIDER_PROBES = 4,
  PROVIDER_STACK_MARK = 0x75c31a9d
};

extern unsigned char client_entry_low[], client_redirect_low[];
extern unsigned char client_ss_transfer_low[], client_release_low[];
extern unsigned char client_stack_low[], client_result_low[];
extern unsigned char client_ss_landing_ok_low[];
extern unsigned char gp_gate_low[], ss_gate_low[], int21_gate_low[];
extern unsigned char prepare_ss_gate_low[];
extern unsigned char provider_probe_low[], provider_stack_low[];
extern unsigned char provider_stack_top_low[];
extern unsigned char provider_gdt_low[], provider_ldt_low[];
extern unsigned char provider_redirect_flags_low[];
extern unsigned char provider_cookie_low[], provider_hits_low[];
extern unsigned char provider_bad_low[];
extern unsigned char provider_exception_hits_low[];
extern unsigned char provider_exception_bad_low[];
extern unsigned char provider_exception_codes_low[];
extern unsigned char provider_exception_eips_low[];
extern unsigned char provider_exception_return_eips_low[];
extern unsigned char provider_exception_esps_low[];
extern unsigned char provider_exception_sses_low[];
extern unsigned char provider_stack_offsets_low[];
extern unsigned char provider_stack_values_low[];
extern unsigned char monitor_resume_offset[], monitor_stack_top[];

static unsigned char idt[0x32 * 8] __attribute__((aligned(8)));
unsigned char monitor_stack[2048]
    __attribute__((aligned(16), section(".monitor_stack")));

static ia16_descriptor_table_t old_gdt, old_idt;
static ia16_mode_segments_t original;
static unsigned old_flags;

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

static void write_descriptor(volatile unsigned char *table, unsigned n,
                             unsigned long base, unsigned long limit,
                             unsigned access, unsigned flags) {
  volatile unsigned char *p = &table[n * 8];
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
  put_text("OWNED375_FAIL ");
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

[[noreturn]] void monitor_resume(void) {
  unsigned hits = *near_word(provider_hits_low);
  unsigned bad = *near_word(provider_bad_low);
  unsigned exception_hits = *near_word(provider_exception_hits_low);
  unsigned exception_bad = *near_word(provider_exception_bad_low);
  unsigned client_ok = *near_word(client_result_low);
  unsigned ss_landing_ok = *near_word(client_ss_landing_ok_low);
  unsigned long cookie = *near_dword(provider_cookie_low);
  unsigned long stack_lo = 0x10000UL + (unsigned short)provider_stack_low;
  unsigned long stack_hi = 0x10000UL + (unsigned short)provider_stack_top_low;
  volatile unsigned char *client_guard =
      (volatile unsigned char *)(unsigned short)client_stack_low;
  volatile unsigned char *provider_guard =
      (volatile unsigned char *)(unsigned short)provider_stack_low;
  volatile unsigned char *gdt =
      (volatile unsigned char *)(unsigned short)provider_gdt_low;
  unsigned long expected_codes[EXPECTED_EXCEPTION_ENTRIES] = {
      0x60, 0x68, 0x70};

  put_text("OWNED375_STATE ");
  put_hex(hits, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex(bad, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex(exception_hits, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex(exception_bad, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex(client_ok, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex(ss_landing_ok, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex(cookie, 8);
  put_text("\r\n");

  if (hits != EXPECTED_PROVIDER_PROBES ||
      exception_hits != EXPECTED_EXCEPTION_ENTRIES || bad ||
      cookie != 0x375c0decUL || client_guard[0] != 0x3c || !ss_landing_ok ||
      client_guard[CLIENT_STACK_SIZE - 1] != 0xa5 ||
      provider_guard[0] != 0x59 ||
      provider_guard[PROVIDER_STACK_SIZE - 1] != 0x95 ||
      monitor_stack[0] != 0x69 || monitor_stack[sizeof(monitor_stack) - 1] != 0x96)
    fail(8);

  for (unsigned i = 0; i < EXPECTED_EXCEPTION_ENTRIES; ++i) {
    unsigned long code = near_dword(provider_exception_codes_low)[i];
    unsigned long eip = near_dword(provider_exception_eips_low)[i];
    unsigned long return_eip =
        near_dword(provider_exception_return_eips_low)[i];
    unsigned long esp = near_dword(provider_exception_esps_low)[i];
    unsigned ss = near_dword(provider_exception_sses_low)[i];
    if (code != expected_codes[i] || eip < 0x10000UL || eip >= 0x12000UL ||
        (esp & 0xffffUL) < 0x1000UL + 64 || (esp & 0xffffUL) >= 0x1400UL || ss != SEL_CLIENT_SS)
      fail(9);
    if ((i == 0 && (esp >> 16) != 0xa55a) ||
        (i == 0 && return_eip != eip) ||
        (i == 1 && return_eip != 0x10000UL +
                                      (unsigned short)client_redirect_low) ||
        (i == 2 && return_eip != eip))
      fail(14);
  }

  for (unsigned i = 0; i < EXPECTED_PROVIDER_PROBES; ++i) {
    unsigned long offset = near_dword(provider_stack_offsets_low)[i];
    unsigned long value = near_dword(provider_stack_values_low)[i];
    if (offset < stack_lo + 64 || offset >= stack_hi ||
        value != (PROVIDER_STACK_MARK ^ i))
      fail(10);
  }

  if (stack_hi - stack_lo != PROVIDER_STACK_SIZE - PROVIDER_STACK_TOP_SLACK ||
      gdt[12 * 8 + 5] != 0x82 || gdt[14 * 8 + 5] != 0x93)
    fail(11);

#ifdef OWNED_EXC_NEGATIVE
  if (!client_ok || exception_bad != 1)
    fail(12);
  put_text("NEGATIVE_REJECTED\r\n");
  fail(3);
#else
  if (!client_ok || exception_bad)
    fail(12);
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

  volatile unsigned *cookie = near_word(provider_cookie_low);
  volatile unsigned *hits = near_word(provider_hits_low);
  volatile unsigned *bad = near_word(provider_bad_low);
  volatile unsigned *exception_hits = near_word(provider_exception_hits_low);
  volatile unsigned *exception_bad = near_word(provider_exception_bad_low);
  if (*cookie != 0x0dec)
    fail(13);
  *hits = 0;
  *bad = 0;
  *exception_hits = 0;
  *exception_bad = 0;
  *near_word(client_result_low) = 0;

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
      .esp = 0x1000UL + CLIENT_STACK_SIZE - 16,
      .ss = SEL_CLIENT_SS};
  ia16_context_transfer32(state);
}

[[noreturn, gnu::section(".start")]] void _start(void) {
  ia16_descriptor_table_t g, i;
  ia16_mode_segments_t pm = {SEL_MONITOR_CODE, SEL_MONITOR_DATA,
                             SEL_MONITOR_ES, SEL_MONITOR_SS};
  volatile unsigned char *gdt =
      (volatile unsigned char *)(unsigned short)provider_gdt_low;
  unsigned long gdt_linear;

  original = __ia16_read_mode_segments();
  old_flags = __ia16_read_flags();
  __builtin_ia16_cli();
  __builtin_ia16_outb(0x70, 0x80);
  __ia16_sgdt(&old_gdt);
  __ia16_sidt(&old_idt);

  for (unsigned n = 0; n < GDT_ENTRIES * 8; ++n)
    gdt[n] = 0;
  for (unsigned n = 0; n < sizeof(idt); ++n)
    idt[n] = 0;

  unsigned long client_code_base =
      ((unsigned long)original.cs << 4) + 0x1000UL - 0x10000UL;
  unsigned long client_data_base =
      ((unsigned long)original.ds << 4) + 0x1000UL - 0x10000UL;
  unsigned long client_stack_base = client_data_base + 0x11000UL;
  unsigned long provider_code_base =
      ((unsigned long)original.cs << 4) + 0x8000UL - 0x18000UL;
  unsigned long provider_data_base =
      ((unsigned long)original.ds << 4) + 0x8000UL - 0x18000UL;
  unsigned long provider_ldt_base =
      ((unsigned long)original.ds << 4) + (unsigned short)provider_ldt_low;

  write_descriptor(gdt, 1, (unsigned long)original.cs << 4, 0xffff, 0x9b, 0);
  write_descriptor(gdt, 2, (unsigned long)original.ds << 4, 0xffff, 0x93, 0);
  write_descriptor(gdt, 3, (unsigned long)original.es << 4, 0xffff, 0x93, 0);
  write_descriptor(gdt, 4, (unsigned long)original.ss << 4, 0xffff, 0x93, 0);
  write_descriptor(gdt, 5, client_code_base, 0x1ffff, 0x9b, 0x40);
  write_descriptor(gdt, 6, client_data_base, 0x1ffff, 0x93, 0x40);
  write_descriptor(gdt, 7, client_stack_base, 0xffff, 0x93, 0);
  write_descriptor(gdt, 8, provider_code_base, 0x1ffff, 0x9b, 0x40);
  write_descriptor(gdt, 9, provider_data_base, 0x1ffff, 0x93, 0x40);
  write_descriptor(gdt, 10, provider_data_base, 0x1ffff, 0x93, 0x40);
  write_descriptor(gdt, 12, provider_ldt_base, 7, 0, 0);
  write_descriptor(gdt, 13, 0, 0, 0, 0);
  write_descriptor(gdt, 14, client_stack_base, 0xffff, 0x93, 0);

  write_gate(0x0c, 0x10000UL + (unsigned short)ss_gate_low,
             SEL_PROVIDER_CODE);
  write_gate(0x0d, 0x10000UL + (unsigned short)gp_gate_low,
             SEL_PROVIDER_CODE);
  write_gate(0x21, 0x10000UL + (unsigned short)int21_gate_low,
             SEL_PROVIDER_CODE);
  write_gate(0x30, 0x10000UL + (unsigned short)prepare_ss_gate_low,
             SEL_PROVIDER_CODE);
  g.limit = GDT_ENTRIES * 8 - 1;
  gdt_linear = ((unsigned long)original.ds << 4) +
               (unsigned short)provider_gdt_low;
  g.base = gdt_linear;
  i.limit = sizeof(idt) - 1;
  i.base = ((unsigned long)original.ds << 4) + (unsigned short)idt;
  __ia16_lgdt(&g);
  __ia16_lidt(&i);

  put_text("\r\nOWNED375_READY ");
  put_hex(original.cs, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex(original.ds, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex((unsigned short)provider_probe_low, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex((unsigned short)client_release_low, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex((unsigned short)client_stack_low, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex((unsigned short)provider_stack_low, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex((unsigned short)provider_stack_top_low, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex((unsigned short)provider_gdt_low, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex((unsigned short)client_ss_transfer_low, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex((unsigned short)client_redirect_low, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex((unsigned short)provider_redirect_flags_low, 4);
  __builtin_ia16_outb(0xe9, ' ');
  put_hex((unsigned short)gp_gate_low, 4);
  put_text("\r\n");

  volatile unsigned char *release =
      (volatile unsigned char *)(unsigned short)client_release_low;
  while (!*release) {
  }

  __ia16_enter_protected_mode(pm);
  enter_client();
}
