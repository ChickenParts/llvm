// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "layout.h"
#include <ia16intrin.h>

extern unsigned char provider_start_low[], provider_exception_low[];
extern unsigned char launch_top_low[], interrupt_top_low[];
extern unsigned char provider_stack_low[], client_stack_low[];
extern unsigned char client_result_low[], provider_result_low[];
extern unsigned char provider_faults_low[];
extern unsigned char monitor_stack_top[];

static unsigned char gdt[14 * 8] __attribute__((aligned(8)));
static unsigned char idt[14 * 8] __attribute__((aligned(8)));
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
  put_text("MIXED_STACK_FAIL ");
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
  if (monitor_address(client_result_low)[0] != 0x5a ||
      monitor_address(provider_result_low)[0] != 0xc3 ||
      monitor_address(client_stack_low)[0] != 0x39 ||
      monitor_address(client_stack_low)[ClientStackSize - 1] != 0x93 ||
      monitor_address(provider_stack_low)[0] != 0x72 ||
      monitor_address(provider_stack_low)[ProviderStackSize - 1] != 0x27)
    fail(4);

  volatile unsigned long *faults =
      (volatile unsigned long *)monitor_address(provider_faults_low);
  for (unsigned i = 0; i != 3; ++i) {
    put_text("MIXED_FAULT_");
    __builtin_ia16_outb(0xe9, '0' + i);
    __builtin_ia16_outb(0xe9, ' ');
    put_text("ss=");
    put_hex32(faults[i * 4]);
    put_text(" esp=");
    put_hex32(faults[i * 4 + 1]);
    put_text(" error=");
    put_hex32(faults[i * 4 + 2]);
    put_text(" eip=");
    put_hex32(faults[i * 4 + 3]);
    put_text("\r\n");
  }
  put_text("MIXED_STACK_SEQUENCE_PASS\r\n");

  __ia16_leave_protected_mode(real_segments);
  __ia16_lgdt(&old_gdt);
  __ia16_lidt(&old_idt);
  __builtin_ia16_outb(0x70, 0);
  __ia16_write_flags(old_flags);
  if ((__ia16_intcall_ax(0x21, 0x3000) & 255) == 0)
    fail(5);
  put_text("MIXED_DOS_RECOVERY\r\n");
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
  descriptor(5, code, 0xffff, 0xfb, 0);
  descriptor(6, data, 0xffff, 0xf3, 0);
  descriptor(7, data, 0xffff, 0xf3, 0x40); // Client SS.B=1.
  descriptor(8, code - 0x10000UL, 0x1ffffUL, 0x9b, 0x40);
  descriptor(9, data - 0x10000UL, 0x1ffffUL, 0x93, 0x40);
  descriptor(10, data + (unsigned short)tss, sizeof(tss) - 1, 0x89, 0);
  descriptor(11, data, 0xffff, 0x93, 0); // Ring-0 B=0 return alias.
  descriptor(12, data, 0xffff, 0x73, 0); // Non-present DPL3 data selector.
  descriptor(13, data, 0xffff, 0xf3, 0); // Client SS.B=0.

  unsigned long esp0 = 0x10000UL + (unsigned short)interrupt_top_low;
  for (unsigned i = 0; i < 4; ++i)
    tss[4 + i] = esp0 >> (8 * i);
  tss[8] = ProviderData;
  tss[102] = sizeof(tss);

  unsigned long fault = 0x10000UL + (unsigned short)provider_exception_low;
  for (unsigned vector = 11; vector <= 13; vector += 2) {
    unsigned char *entry = &idt[vector * 8];
    entry[0] = fault;
    entry[1] = fault >> 8;
    entry[2] = ProviderCode;
    entry[5] = 0x8e;
    entry[6] = fault >> 16;
    entry[7] = fault >> 24;
  }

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
      .ss = ProviderData,
      .eip = 0x10000UL + (unsigned short)provider_start_low,
      .esp = 0x10000UL + (unsigned short)launch_top_low,
      .eflags = 2};
  ia16_context_transfer32(provider);
}
