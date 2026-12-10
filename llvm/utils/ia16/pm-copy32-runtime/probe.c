// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

enum {
  Code = 8, Data = 16, Extra = 24, Stack = 32, FlatA = 40, FlatB = 48,
  Window = 64, Block = 32768
};

static unsigned char gdt[56], idt[14 * 8];
static unsigned char input[Window], output[Window], block[Block];

extern unsigned short probe_limit_faults(void);
extern unsigned long read_aux_segments(void);
extern void set_aux_segments(unsigned short fs, unsigned short gs);
extern void limit_fault_entry(void);
extern void unexpected_fault_entry(void);

static void descriptor(unsigned short selector, unsigned long base,
                       unsigned short limit, unsigned char access,
                       unsigned char limit_hi) {
  unsigned char *d = gdt + selector;
  d[0] = limit;
  d[1] = limit >> 8;
  d[2] = base;
  d[3] = base >> 8;
  d[4] = base >> 16;
  d[5] = access;
  d[6] = limit_hi;
  d[7] = base >> 24;
}

static void gate(unsigned vector, void (*handler)(void)) {
  unsigned char *entry = idt + 8 * vector;
  unsigned short ip = (unsigned short)handler;
  entry[0] = ip;
  entry[1] = ip >> 8;
  entry[2] = Code;
  entry[3] = 0;
  entry[4] = 0;
  entry[5] = 0x86;
  entry[6] = 0;
  entry[7] = 0;
}

static void text(const char *str) {
  while (*str)
    __builtin_ia16_outb(0xe9, *str++);
}

static unsigned check_overlap(void) {
  const unsigned long high = 0x01112345UL;
  for (unsigned i = 0; i != Window; ++i)
    input[i] = 7 + 11 * i;

  for (unsigned backward = 0; backward != 2; ++backward) {
    for (unsigned distance = 0; distance != 8; distance += 2) {
      for (unsigned length = 0; length != 20; ++length) {
        unsigned first = 9 + (length & 3);
        unsigned src = backward ? first : first + distance;
        unsigned dst = backward ? first + distance : first;
        __ia16_pm_memmove32(FlatA, high, Data, (unsigned short)input, Window, 0);
        __ia16_pm_memmove32(FlatB, high + dst, FlatA, high + src, length,
                            backward != 0);
        if (__ia16_read_flags() & 0x600)
          return 4;
        __ia16_pm_memmove32(Data, (unsigned short)output, FlatA, high, Window, 0);
        for (unsigned i = 0; i != Window; ++i) {
          unsigned from = i >= dst && i < dst + length ? src + i - dst : i;
          if (output[i] != input[from])
            return 1;
        }
      }
    }
  }
  return 0;
}

static unsigned char pattern(unsigned i) {
  return 17 + (i >> 8) * 13 + i * 5;
}

static unsigned check_block(void) {
  // Both high windows have the same low 16 offset bits. Loading different
  // sentinels in them detects an accidental 16-bit address size.
  const unsigned long high = 0x0121fffdUL, other = 0x0131fffdUL;
  for (unsigned i = 0; i != Block; ++i)
    block[i] = pattern(i);
  __ia16_pm_memmove32(FlatA, high, Data, (unsigned short)block, Block, 0);
  for (unsigned i = 0; i != Block; ++i)
    block[i] = ~pattern(i);
  __ia16_pm_memmove32(FlatB, other, Data, (unsigned short)block, Block, 0);
  __ia16_pm_memmove32(Data, (unsigned short)block, FlatA, high, Block, 0);
  for (unsigned i = 0; i != Block; ++i)
    if (block[i] != pattern(i))
      return 2;

  __ia16_pm_memmove32(FlatA, high, FlatB, other, Block, 1);
  if (__ia16_read_flags() & 0x600)
    return 4;
  __ia16_pm_memmove32(Data, (unsigned short)block, FlatA, high, Block, 0);
  for (unsigned i = 0; i != Block; ++i)
    if (block[i] != (unsigned char)~pattern(i))
      return 3;
  return 0;
}

unsigned short copy_probe(void) {
  ia16_mode_segments_t real = __ia16_read_mode_segments();
  unsigned long real_aux = read_aux_segments();
  ia16_mode_segments_t pm = {Code, Data, Extra, Stack};
  unsigned long data_base = (unsigned long)real.ds << 4;
  ia16_descriptor_table_t old_gdt, old_idt;
  ia16_descriptor_table_t g = {sizeof(gdt) - 1, data_base + (unsigned short)gdt};
  ia16_descriptor_table_t i = {sizeof(idt) - 1, data_base + (unsigned short)idt};

  __builtin_ia16_cli();
  __builtin_ia16_outb(0x70, 0x80);
  __builtin_ia16_outb(0x92, (__builtin_ia16_inb(0x92) & 0xfe) | 2);
  for (unsigned offset = 0; offset != 8; ++offset)
    gdt[offset] = 0;
  descriptor(Code, (unsigned long)real.cs << 4, 0xffff, 0x9b, 0);
  descriptor(Data, data_base, 0xffff, 0x93, 0);
  descriptor(Extra, (unsigned long)real.es << 4, 0xffff, 0x93, 0);
  descriptor(Stack, (unsigned long)real.ss << 4, 0xffff, 0x93, 0);
  descriptor(FlatA, 0, 0xffff, 0x93, 0xcf);
  descriptor(FlatB, 0, 0xffff, 0x93, 0xcf);
  for (unsigned v = 0; v != 13; ++v)
    gate(v, unexpected_fault_entry);
  gate(13, limit_fault_entry);
  __ia16_sgdt(&old_gdt);
  __ia16_sidt(&old_idt);
  __ia16_lgdt(&g);
  __ia16_enter_protected_mode(pm);
  __ia16_lidt(&i);
  set_aux_segments(FlatA, Extra);
  unsigned short sp = __ia16_read_stack_pointer();

  // Compare the actual post-copy limit behavior with the pre-copy behavior.
  // Some QEMU TCG profiles do not fault on every ordinary segment access.
  unsigned initial_limits = probe_limit_faults();
  unsigned result = check_overlap();
  if (!result)
    result = check_block();
  unsigned final_limits = probe_limit_faults();
  ia16_mode_segments_t current = __ia16_read_mode_segments();
  if (!result && (final_limits != initial_limits || current.ds != Data ||
                  current.es != Extra ||
                  read_aux_segments() != ((unsigned long)Extra << 16 | FlatA) ||
                  __ia16_read_stack_pointer() != sp || (__ia16_read_flags() & 0x600)))
    result = 4;

  __ia16_leave_protected_mode(real);
  set_aux_segments((unsigned short)real_aux, (unsigned short)(real_aux >> 16));
  __ia16_lgdt(&old_gdt);
  __ia16_lidt(&old_idt);
  __builtin_ia16_outb(0x70, 0);
  if (!result && (__ia16_read_msw() & 1))
    result = 5;
  if (result) {
    text("PM_COPY_FAIL ");
    __builtin_ia16_outb(0xe9, '0' + result);
    text("\n");
  } else {
    text("PM_COPY_OK limits=");
    __builtin_ia16_outb(0xe9, '0' + final_limits);
    text("\n");
  }
  return result;
}
