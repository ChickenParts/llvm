// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

extern unsigned char client_entry_low[], client_handler_low[],
    monitor_stack_top[];
#ifdef IA16_TRANSFER_INT31
#define CLIENT_VECTOR 0x31
#else
#define CLIENT_VECTOR 3
#endif
static unsigned char gdt[56], idt[(CLIENT_VECTOR + 1) * 8];
static unsigned char client_stack[1024] __attribute__((aligned(16)));
unsigned char monitor_stack[2048] __attribute__((aligned(16)));
static volatile unsigned visits;
static ia16_descriptor_table_t old_gdt, old_idt;
static ia16_mode_segments_t original;
static unsigned short old_flags;

static void descriptor(unsigned n, unsigned long base, unsigned long limit,
                       unsigned access, unsigned flags) {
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
  if (client_stack[0] != 0x3c || client_stack[1023] != 0xa5 ||
      monitor_stack[0] != 0x69 || monitor_stack[2047] != 0x96)
    __builtin_ia16_outb(0xf4, 1);
  if (++visits < 2)
    enter_client();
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
  gate(CLIENT_VECTOR, 0x10000UL + (unsigned short)client_handler_low, 40);
  g.limit = sizeof(gdt) - 1;
  g.base = ((unsigned long)original.ds << 4) + (unsigned short)gdt;
  i.limit = sizeof(idt) - 1;
  i.base = ((unsigned long)original.ds << 4) + (unsigned short)idt;
  __ia16_lgdt(&g);
  __ia16_lidt(&i);
  __ia16_enter_protected_mode(pm);
  enter_client();
}
