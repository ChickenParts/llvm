/* C23-only disposable DOS probe of IA16 mode-switch helpers. */
#include <ia16intrin.h>

static unsigned char gdt[40];
static volatile unsigned short visits;

static void descriptor(unsigned n, unsigned long base, unsigned char access) {
  unsigned char *p = &gdt[n * 8];
  p[0] = 255; p[1] = 255;
  p[2] = base; p[3] = base >> 8; p[4] = base >> 16;
  p[5] = access; p[6] = 0; p[7] = base >> 24;
}

__attribute__((section(".start"), noreturn)) void _start(void) {
  ia16_descriptor_table_t oldg, oldi, g, checkg, checki;
  ia16_mode_segments_t original = __ia16_read_mode_segments();
  ia16_mode_segments_t pm = {8, 16, 24, 32};
  unsigned short flags = __ia16_read_flags();
  unsigned short result = 0;
  visits = 0;
  __builtin_ia16_cli();
  /* QEMU's RTC NMI mask; the disposable guest owns this port. */
  __builtin_ia16_outb(0x70, 0x80);
  __ia16_sgdt(&oldg); __ia16_sidt(&oldi);
  descriptor(1, (unsigned long)original.cs << 4, 0x9b);
  descriptor(2, (unsigned long)original.ds << 4, 0x93);
  descriptor(3, (unsigned long)original.es << 4, 0x93);
  descriptor(4, (unsigned long)original.ss << 4, 0x93);
  g.limit = sizeof(gdt) - 1;
  g.base = ((unsigned long)original.ds << 4) + (unsigned short)gdt;
  unsigned short sp = __ia16_read_stack_pointer();
  for (unsigned i = 0; i < 2; ++i) {
    __ia16_lgdt(&g);
    __ia16_enter_protected_mode(pm);
    if (!(__ia16_read_cr0() & 1)) result |= 1;
    ++visits;
    __ia16_leave_protected_mode(original);
    if (__ia16_read_cr0() & 1) result |= 2;
    __ia16_lgdt(&oldg); __ia16_lidt(&oldi);
  }
  __ia16_sgdt(&checkg); __ia16_sidt(&checki);
  ia16_mode_segments_t restored = __ia16_read_mode_segments();
  if (visits !=
#ifdef IA16_NEGATIVE_COMPARE
      3
#else
      2
#endif
      || __ia16_read_stack_pointer() != sp ||
      checkg.base != oldg.base || checkg.limit != oldg.limit ||
      checki.base != oldi.base || checki.limit != oldi.limit ||
      restored.cs != original.cs || restored.ds != original.ds ||
      restored.es != original.es || restored.ss != original.ss) result |= 4;
  __builtin_ia16_outb(0x70, 0);
  __ia16_write_flags(flags);
  if ((__ia16_read_flags() & 0x200) != (flags & 0x200)) result |= 16;
  if ((__ia16_intcall_ax(0x21, 0x3000) & 255) == 0) result |= 8;
  __builtin_ia16_outb(0xf4, result);
  for (;;) __builtin_ia16_hlt();
}
