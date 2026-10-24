// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

typedef unsigned char u8;
typedef unsigned short u16;

static u16 read_cs(void) {
  u16 value;
  __asm__ volatile("movw %%cs, %0" : "=r"(value));
  return value;
}

static u16 read_ss(void) {
  u16 value;
  __asm__ volatile("movw %%ss, %0" : "=r"(value));
  return value;
}

static u16 read_ds(void) {
  u16 value;
  __asm__ volatile("movw %%ds, %0" : "=r"(value));
  return value;
}

static u16 read_es(void) {
  u16 value;
  __asm__ volatile("movw %%es, %0" : "=r"(value));
  return value;
}

static u16 read_sp(void) {
  u16 value;
  __asm__ volatile("movw %%sp, %0" : "=r"(value));
  return value;
}

/* Called only after the assembly harness has entered protected-mode CPL3.
 * This function has an i386 target so the 32-bit API boundary is exercised
 * without raising the baseline code's instruction-set requirement. */
__attribute__((noinline, target("arch=i386")))
static u8 probe_eflags(void) {
  const __ia16_u32 original = __ia16_read_eflags();
  const __ia16_u32 control = 0x00003200UL; /* IF and IOPL */
  const __ia16_u32 vm = 0x00020000UL;
  u16 fs, gs;

  __asm__ volatile("movw %%fs, %0\n\tmovw %%gs, %1"
                   : "=r"(fs), "=r"(gs));
  if (fs != 0x23 || gs != 0x23)
    return 25;

  if ((original & (control | vm)) != 0)
    return 20;
  if ((original & 2) == 0)
    return 21;

  __ia16_write_eflags(original ^ 1UL);
  if ((__ia16_read_eflags() & 1) == (original & 1))
    return 22;
  if ((__ia16_read_eflags() & control) != 0)
    return 23;

  __ia16_write_eflags(original);
  __ia16_write_eflags(original | control);
  if ((__ia16_read_eflags() & control) != 0)
    return 24;

  __ia16_write_eflags(original);
  return 0;
}

/* This remains 8086-targeted. In particular, only the call into the separate
 * EFLAGS helper crosses the i386 target boundary. */
u8 flags_probe(void) {
  const u16 iopl_if = 0x3200;
  u16 original;
  u16 after;
  u16 requested;
  u16 sp;
  u8 result;

  if (read_cs() != 0x1b || read_ss() != 0x23 || read_ds() != 0x23 ||
      read_es() != 0x23)
    return 1;
  sp = read_sp();
  if (sp < 0xc000 || sp >= 0xe000)
    return 2;

  original = __ia16_read_flags();
  if ((original & iopl_if) != 0)
    return 3;
  if ((original & 2) == 0)
    return 4;

  __ia16_write_flags(original ^ 1);
  after = __ia16_read_flags();
  if ((after & 1) == (original & 1))
    return 5;
  if ((after & iopl_if) != 0)
    return 6;

  __ia16_write_flags(original);
  requested = original | iopl_if;
  __ia16_write_flags(requested);
  after = __ia16_read_flags();
  if ((after & iopl_if) != (original & iopl_if))
    return 7;
  __ia16_write_flags(original);

  result = probe_eflags();
  if (result != 0)
    return (u8)(10 + result);
  return 0;
}
