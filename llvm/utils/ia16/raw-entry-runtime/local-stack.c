#include <ia16intrin.h>

extern unsigned char __raw_stack_end[] __attribute__((aligned(2)));
extern unsigned char __raw_snapshot_scratch[28] __attribute__((aligned(2)));

[[noreturn]]
[[clang::ia16_raw_entry(__raw_stack_end, IA16_ENTRY_SEGMENT_CS,
                       IA16_ENTRY_SEGMENT_CS, IA16_ENTRY_CLEAR_DF,
                       ENABLE_IF, IA16_ENTRY_CAPTURE_INCOMING,
                       __raw_snapshot_scratch)]]
void raw_entry(ia16_entry_snapshot_t incoming) {
  // Require local stack storage, which used to produce an unencodable
  // LEA with SP as the address base. Exercise the storage after entry too.
  volatile unsigned short locals[10];
  for (unsigned short i = 0; i != 10; ++i)
    locals[i] = incoming.ax + i;

  unsigned short flags, cs, ds, es, ss;
  __asm__ volatile("pushfw; popw %0" : "=r"(flags));
  __asm__ volatile("movw %%cs, %0" : "=r"(cs));
  __asm__ volatile("movw %%ds, %0" : "=r"(ds));
  __asm__ volatile("movw %%es, %0" : "=r"(es));
  __asm__ volatile("movw %%ss, %0" : "=r"(ss));

  unsigned short ok =
      incoming.ax == 0x1111 && incoming.bx == 0x2222 &&
      incoming.cx == 0x3333 && incoming.dx == 0x4444 &&
      incoming.si == 0x5555 && incoming.di == 0x6666 &&
      incoming.bp == 0x7777 && incoming.ds == 0x2000 &&
      incoming.es == 0x3000 && incoming.ss == 0x4000 &&
      incoming.sp == ENTRY_SP && incoming.cs == 0x1000 &&
      incoming.ip == (unsigned short)raw_entry &&
      (incoming.flags & 0x0fd7) == (0x0e47 ^ NEGATIVE) &&
      cs == 0x1000 && ds == cs && es == cs && ss == cs &&
      (flags & 0x0600) == (ENABLE_IF ? 0x0200 : 0) &&
      *(volatile unsigned short *)0xe000 == 0x7654 &&
      *(volatile unsigned short *)0xf000 == 0x4567 &&
      *(volatile unsigned short *)0x8ffe == 0xabcd &&
      *(volatile unsigned short *)0x901c == 0xdcba;
  for (unsigned short i = 0; i != 10; ++i)
    if (locals[i] != 0x1111 + i)
      ok = 0;

  __asm__ volatile("outb %0, $0xf4" : : "a"((unsigned char)(ok ? 0x10 : 0x11)));
  for (;;)
    __asm__ volatile("cli; hlt");
}
