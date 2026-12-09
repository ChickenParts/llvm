// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "layout.h"
#include <ia16intrin.h>

extern unsigned char provider_start_low[], provider_gate_low[];
#if CPL3_CHAIN || CPL3_VECTOR
extern unsigned char provider_default_table_low[];
#endif
#if CPL3_VECTOR
static unsigned char pic_mask;
#endif
#if CPL3_MIXED_DEBUG
extern unsigned char provider_debug_low[], provider_debug_base_low[];
#endif
#if CPL3_EXCEPTION
extern unsigned char provider_exception_low[];
#endif
#if CPL3_EXACT_ALLOCA
extern unsigned char provider_exact_alloca_low[];
#endif
extern unsigned char launch_top_low[], interrupt_top_low[];
extern unsigned char provider_stack_low[], client_stack_low[];
extern unsigned char client_result_low[], provider_result_low[];
extern unsigned char provider_client_esps_low[];
extern unsigned char monitor_stack_top[];

static unsigned char gdt[(CPL3_MIXED_STACK ? 14 : CPL3_EXCEPTION ? 13 : CPL3_STACK16 || CPL3_SEGMENT_ACCESS ? 12 : 11) * 8]
    __attribute__((aligned(8)));
static unsigned char idt[(CPL3_VECTOR ? 256 : 0x32) * 8]
    __attribute__((aligned(8), section(".monitor_idt")));
static volatile unsigned char tss[104] __attribute__((aligned(4)));
unsigned char monitor_stack[1024] __attribute__((section(".monitor_stack")));
static ia16_descriptor_table_t old_gdt, old_idt;
static ia16_mode_segments_t real_segments;
static unsigned old_flags;

static void put_text(const char *text) {
  while (*text)
    __builtin_ia16_outb(0xe9, *text++);
}

static void put_hex32(unsigned long value) {
  static const char digits[] = "0123456789abcdef";
  for (unsigned i = 8; i != 0; --i)
    __builtin_ia16_outb(0xe9, digits[(value >> ((i - 1) * 4)) & 15]);
}

[[noreturn]] static void fail(unsigned code) {
  put_text("CPL3_GUEST_FAIL ");
  put_hex32(code);
  put_text("\r\n");
  __builtin_ia16_outb(0xf4, code);
  for (;;)
    __builtin_ia16_hlt();
}

static volatile unsigned char *monitor_address(unsigned char *symbol) {
  return (volatile unsigned char *)(unsigned short)symbol;
}

static void descriptor(unsigned index, unsigned long base, unsigned long limit,
                       unsigned access, unsigned flags) {
  unsigned char *out = &gdt[index * 8];
  out[0] = limit;
  out[1] = limit >> 8;
  out[2] = base;
  out[3] = base >> 8;
  out[4] = base >> 16;
  out[5] = access;
  out[6] = flags | ((limit >> 16) & 15);
  out[7] = base >> 24;
}

[[noreturn]] void monitor_resume(void) {
  if (monitor_address(client_result_low)[0] != ((CPL3_STACK16 || CPL3_EXCEPTION || CPL3_MIXED_DEBUG || CPL3_CHAIN || CPL3_VECTOR || CPL3_FAR_HANDLER) ? 0x5a : 0x6b) ||
      monitor_address(provider_result_low)[0] != 0xc3 ||
      monitor_address(client_stack_low)[0] != 0x39 ||
      monitor_address(client_stack_low)[ClientStackSize - 1] != 0x93 ||
      monitor_address(provider_stack_low)[0] != 0x72 ||
      monitor_address(provider_stack_low)[ProviderStackSize - 1] != 0x27)
    fail(4);

  const volatile unsigned long *client_esps =
      (const volatile unsigned long *)monitor_address(provider_client_esps_low);
  put_text("CPL3_SAVED_ESP");
  for (unsigned i = 0; i < (CPL3_CHAIN ? 9 : CPL3_MIXED_DEBUG || CPL3_VECTOR || CPL3_RESUME_AC ? 1 : CPL3_EXCEPTION ? 2 : CPL3_STACK16 ? 3 : CPL3_FAR_HANDLER ? 3 : 4); ++i) {
    __builtin_ia16_outb(0xe9, ' ');
    put_hex32(client_esps[i]);
  }
  put_text("\r\n");

  __ia16_leave_protected_mode(real_segments);
  __ia16_lgdt(&old_gdt);
  __ia16_lidt(&old_idt);
#if CPL3_VECTOR
  __builtin_ia16_outb(0x21, pic_mask);
#endif
  __builtin_ia16_outb(0x70, 0);
  __ia16_write_flags(old_flags);
  if ((__ia16_intcall_ax(0x21, 0x3000) & 255) == 0)
    fail(5);
  put_text("CPL3_DOS_RECOVERY\r\n");
  __ia16_intcall_ax(0x21, 0x4c00);
  fail(6);
}

[[noreturn, gnu::section(".start")]] void _start(void) {
  real_segments = __ia16_read_mode_segments();
  old_flags = __ia16_read_flags();
  __builtin_ia16_cli();
  __builtin_ia16_outb(0x70, 0x80);
  __ia16_sgdt(&old_gdt);
  __ia16_sidt(&old_idt);

  unsigned long code = (unsigned long)real_segments.cs << 4;
  unsigned long data = (unsigned long)real_segments.ds << 4;
  descriptor(1, code, 0xffff, 0x9b, 0);
  descriptor(2, data, 0xffff, 0x93, 0);
#if CPL3_STACK16
  descriptor(5, code, 0xffff, 0xfb, 0);
  descriptor(6, data, 0xffff, 0xf3, 0);
#if CPL3_MIXED_STACK
  descriptor(7, data, 0xffff, 0xf3, 0x40);
  descriptor(ClientStack16 >> 3, data, 0xffff, 0xf3, 0);
#else
  descriptor(7, data, 0xffff, 0xf3, 0);
#endif
  // Provider ESP lies in its 0x10000–0x1ffff offset window.
  descriptor(11, data, 0xffff, 0x93, 0);
#elif CPL3_EXCEPTION
  descriptor(5, code, 0xffff, 0xfb, 0);
  descriptor(6, data, 0xffff, 0xf3, 0);
  descriptor(7, data, 0xffff, 0xf3, 0x40);
#else
  descriptor(5, code - 0xf000UL, 0x1ffffUL, 0xfb, 0x40);
  descriptor(6, data - 0xf000UL, 0x1ffffUL, 0xf3, 0x40);
  descriptor(7, data - 0xe000UL, 0x1ffffUL, 0xf3, 0x40);
#endif
#if CPL3_EXCEPTION
  descriptor(12, data, 0xffff, 0x73, 0);
#endif
  descriptor(8, code - 0x10000UL, 0x1ffffUL, 0x9b, 0x40);
  descriptor(9, data - 0x10000UL, 0x1ffffUL, 0x93, 0x40);
  descriptor(10, data + (unsigned short)tss, sizeof(tss) - 1, 0x89, 0);
#if CPL3_SEGMENT_ACCESS
  // Give the provider a different SS selector with the same base as DS.
  descriptor(ReturnStack >> 3, data - 0x10000UL, 0x1ffffUL, 0x93, 0x40);
#endif

  // A 32-bit TSS uses offsets 4/8 for ESP0/SS0. Its I/O bitmap begins
  // beyond the descriptor limit, so the IOPL=0 client cannot use ports.
  unsigned long esp0 = 0x10000UL + (unsigned short)interrupt_top_low;
  for (unsigned i = 0; i < 4; ++i)
    tss[4 + i] = esp0 >> (8 * i);
  tss[8] = ProviderData;
  tss[102] = sizeof(tss);
#if CPL3_EXCEPTION
  unsigned long fault = 0x10000UL + (unsigned short)provider_exception_low;
#if CPL3_RESUME_AC
  const unsigned first_exception = 17, last_exception = 17;
#else
  const unsigned first_exception = 11, last_exception = 13;
#endif
  for (unsigned vector = first_exception; vector <= last_exception; vector += 2) {
    unsigned char *exception = &idt[vector * 8];
    exception[0] = fault;
    exception[1] = fault >> 8;
    exception[2] = ProviderCode;
    exception[5] = 0x8e;
    exception[6] = fault >> 16;
    exception[7] = fault >> 24;
  }
#endif
#if CPL3_MIXED_DEBUG
  *(volatile unsigned long *)monitor_address(provider_debug_base_low) =
      code - 0x10000UL;
  unsigned long debug = 0x10000UL + (unsigned short)provider_debug_low;
  unsigned char *vector1 = &idt[8];
  vector1[0] = debug;
  vector1[1] = debug >> 8;
  vector1[2] = ProviderCode;
  vector1[5] = 0x8e;
  vector1[6] = debug >> 16;
  vector1[7] = debug >> 24;
#endif
#if CPL3_CHAIN || CPL3_VECTOR
  unsigned long base = 0x10000UL + (unsigned short)provider_default_table_low;
  unsigned long gate = base + 0x31 * X86_OWNED_CPL3_INTERRUPT32_TABLE_STRIDE;
#if CPL3_VECTOR
  static const unsigned char vectors[] = {0, 8, 0x7f, 0x80, 0xff};
  for (unsigned i = 0; i < sizeof(vectors); ++i) {
    unsigned vector = vectors[i];
    unsigned long entry = base + vector * X86_OWNED_CPL3_INTERRUPT32_TABLE_STRIDE;
    unsigned char *irq = &idt[vector * 8];
    irq[0] = entry;
    irq[1] = entry >> 8;
    irq[2] = ProviderCode;
    irq[5] = vector == 8 ? 0x8e : 0xee;
    irq[6] = entry >> 16;
    irq[7] = entry >> 24;
  }
  pic_mask = __builtin_ia16_inb(0x21);
  __builtin_ia16_outb(0x21, 0xfe);
#endif
#else
  unsigned long gate = 0x10000UL + (unsigned short)provider_gate_low;
#endif
  unsigned char *out = &idt[0x31 * 8];
  out[0] = gate;
  out[1] = gate >> 8;
  out[2] = ProviderCode;
  out[5] = 0xee;
  out[6] = gate >> 16;
  out[7] = gate >> 24;

#if CPL3_EXACT_ALLOCA
  unsigned long exact = 0x10000UL + (unsigned short)provider_exact_alloca_low;
  unsigned char *irq = &idt[0x30 * 8];
  irq[0] = exact;
  irq[1] = exact >> 8;
  irq[2] = ProviderCode;
  irq[5] = 0x8e;
  irq[6] = exact >> 16;
  irq[7] = exact >> 24;
#endif

  monitor_address(client_stack_low)[0] = 0x39;
  monitor_address(client_stack_low)[ClientStackSize - 1] = 0x93;
  monitor_address(provider_stack_low)[0] = 0x72;
  monitor_address(provider_stack_low)[ProviderStackSize - 1] = 0x27;
  ia16_descriptor_table_t gdtr = {sizeof(gdt) - 1, data + (unsigned short)gdt};
  ia16_descriptor_table_t idtr = {sizeof(idt) - 1, data + (unsigned short)idt};
  __ia16_lgdt(&gdtr);
  __ia16_lidt(&idtr);
  ia16_mode_segments_t pm = {MonitorCode, MonitorData, MonitorData,
                             MonitorData};
  __ia16_enter_protected_mode(pm);
  ia16_context32_t provider = {
      .cs = ProviderCode,
      .ds = ProviderData,
      .es = ProviderData,
#if CPL3_SEGMENT_ACCESS
      .ss = ReturnStack,
#else
      .ss = ProviderData,
#endif
      .eip = 0x10000UL + (unsigned short)provider_start_low,
      .esp = 0x10000UL + (unsigned short)launch_top_low,
      .eflags = 2};
  ia16_context_transfer32(provider);
}
