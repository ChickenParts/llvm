/* C23-only disposable DOS probe of IA16 mode-switch helpers. */
#include <ia16intrin.h>

static unsigned char gdt[40];
static unsigned char idt[24] __attribute__((aligned(8)));
static volatile unsigned short visits;

[[gnu::interrupt]] __attribute__((noinline, used))
void pm_nmi(ia16_interrupt_frame_ptr_t) {}

static void descriptor(unsigned n, unsigned long base, unsigned char access) {
  unsigned char *p = &gdt[n * 8];
  p[0] = 255; p[1] = 255;
  p[2] = base; p[3] = base >> 8; p[4] = base >> 16;
  p[5] = access; p[6] = 0; p[7] = base >> 24;
}

static void interrupt_gate(unsigned char *p, unsigned short offset,
                           unsigned short selector) {
  p[0] = offset; p[1] = offset >> 8;
  p[2] = selector; p[3] = selector >> 8;
  p[4] = 0; p[5] = 0x86; p[6] = 0; p[7] = 0;
}

static void debug_text(const char *text) {
  while (*text)
    __builtin_ia16_outb(0xe9, *text++);
}

__attribute__((section(".start"), noreturn)) void _start(void) {
  ia16_descriptor_table_t oldg, oldi, g, checkg, checki;
  ia16_descriptor_table_t idtr;
  ia16_mode_segments_t original = __ia16_read_mode_segments();
  ia16_mode_segments_t pm = {8, 16, 24, 32};
  unsigned short flags = __ia16_read_flags();
  unsigned char nmi_mask = __builtin_ia16_inb(0x70);
  unsigned char master_mask = __builtin_ia16_inb(0x21);
  unsigned char slave_mask = __builtin_ia16_inb(0xa1);
  unsigned short result = 0;
  visits = 0;
  __builtin_ia16_cli();
  __builtin_ia16_outb(0x70, nmi_mask | 0x80);
  __builtin_ia16_outb(0x21, 0xff);
  __builtin_ia16_outb(0xa1, 0xff);
  __ia16_sgdt(&oldg); __ia16_sidt(&oldi);
  for (unsigned n = 0; n < sizeof(idt); ++n)
    idt[n] = 0;
  descriptor(1, (unsigned long)original.cs << 4, 0x9b);
  descriptor(2, (unsigned long)original.ds << 4, 0x93);
  descriptor(3, (unsigned long)original.es << 4, 0x93);
  descriptor(4, (unsigned long)original.ss << 4, 0x93);
  interrupt_gate(&idt[2 * 8], (unsigned short)(unsigned long)pm_nmi, 8);
  g.limit = sizeof(gdt) - 1;
  g.base = ((unsigned long)original.ds << 4) + (unsigned short)gdt;
  idtr.limit = sizeof(idt) - 1;
  idtr.base = ((unsigned long)original.ds << 4) + (unsigned short)idt;
  unsigned short sp = __ia16_read_stack_pointer();
  for (unsigned iteration = 0; iteration < 2; ++iteration) {
    __ia16_lgdt(&g);
    __ia16_lidt(&idtr);
    __ia16_enter_protected_mode(pm);
    if (!(__ia16_read_cr0() & 1)) result |= 1;
    ++visits;
    if (iteration == 0) {
      /* The handler has no data references and no loadds attribute. Its
       * generated prologue may use the interrupted stack, but must not rely
       * on DS, which is not a part of this protected-mode NMI gate contract. */
      __builtin_ia16_outb(0x70, nmi_mask & 0x7f);
      debug_text("PM16_NMI_READY\n");
      __ia16_write_flags(0x0403); /* CF=1, DF=1, IF=0. */
      __builtin_ia16_hlt();
      unsigned short returned_flags = __ia16_read_flags();
      if ((returned_flags & 0x0601) != 0x0401 ||
          !(__ia16_read_cr0() & 1))
        result |= 32;
      /* C code outside the gate uses the ordinary DF-clear convention. */
      __ia16_write_flags(returned_flags & ~0x0400);
      debug_text("PM16_NMI_RESUMED\n");
      __builtin_ia16_outb(0x70, nmi_mask | 0x80);
    }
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
  __builtin_ia16_outb(0x70, nmi_mask);
  __builtin_ia16_outb(0x21, master_mask);
  __builtin_ia16_outb(0xa1, slave_mask);
  __ia16_write_flags(flags);
  if ((__ia16_read_flags() & 0x200) != (flags & 0x200)) result |= 16;
  if ((__ia16_intcall_ax(0x21, 0x3000) & 255) == 0) result |= 8;
  __builtin_ia16_outb(0xf4, result);
  for (;;) __builtin_ia16_hlt();
}
