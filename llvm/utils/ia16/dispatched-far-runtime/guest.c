// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

typedef unsigned short word;
typedef unsigned long dword;
enum { Stride = 512 };

volatile ia16_dispatched_far_control_t control = {0};
extern word slots_bottom[], slots_top[], entry_offset[];
static volatile word visits, deepest, last_flags, legacy_visits;
#if WIDE_TEST
static volatile word wide_checks;
static volatile word foreign_stack[256] = {[0] = 0x1234, [255] = 0x5678};
#endif

[[noreturn]] static void finish(unsigned char code) {
  __builtin_ia16_outb(0x80, '8');
  __builtin_ia16_outb(0x80, '6');
  __builtin_ia16_outb(0x80, 'B');
  __builtin_ia16_outb(0x80, 'o');
  __builtin_ia16_outb(0x80, 'x');
  __builtin_ia16_outb(0x80, 0);
  __builtin_ia16_outb(0x80, 1);
  __builtin_ia16_outb(0x100, 4);
  __builtin_ia16_outb(0x101, code);
  const char *tag = "LLVM404_RESULT=";
  while (*tag)
    __builtin_ia16_outb(0xe9, *tag++);
  __builtin_ia16_outb(0xe9, 'A' + code);
  __builtin_ia16_outb(0xe9, 10);
  __builtin_ia16_outb(0xf4, code);
  for (;;)
    __builtin_ia16_hlt();
}

static word load_segment(void) {
  return __builtin_ia16_segment((dword)(volatile void __far *)&control);
}

static dword target(void) {
  return __builtin_ia16_mkfp(load_segment(), (word)entry_offset);
}

static void call_word(word mode, __ia16_regs *result) {
  word cs = load_segment();
  __ia16_regs supplied = {
      mode, 0x2165, 0x3276, 0x4387, 0x5498, 0x65a9, 0x76ba, cs, cs + 2, 0};
  volatile word guard = 0x5d46;
  __ia16_farcall(target(), &supplied);
  if (guard != 0x5d46)
    finish(1);
  if (supplied.bx != 0x2165 || supplied.cx != 0x3276 ||
      supplied.dx != 0x4387 || supplied.si != 0x5498 ||
      supplied.di != 0x65a9 || supplied.bp != 0x76ba ||
      supplied.ds != cs || supplied.es != cs + 2)
    finish(2);
  result->flags = supplied.flags;
  result->ax = supplied.ax;
}

static void check_entry(word sp, word flags) {
  word depth = control.active_depth;
  word top = (word)slots_top - (depth - 1) * Stride;
  if ((__ia16_read_flags() & 0x0600) || !depth ||
      depth > IA16_DISPATCHED_FAR_MAX_DEPTH || sp < top - Stride ||
      sp >= top)
    finish(3);
  if (depth > deepest)
    deepest = depth;
  ++visits;
  last_flags = flags;
}

void legacy(ia16_dispatched_far_regs16_ptr_t regs) {
  word marker;
  check_entry((word)&marker, regs->flags);
  ++legacy_visits;
  word depth = control.active_depth;
  if (regs->ax == 1) {
    __ia16_regs nested;
    call_word(1, &nested);
    if (control.active_depth != depth || regs->ax != 1 || regs->bx != 0x2165 ||
        nested.ax != (depth == 4 ? 1 : 42) ||
        (nested.flags & 1) != (depth == 4))
      finish(4);
  }
  regs->ax = 42;
  regs->ds = 7;
  regs->es = 8;
  // Changes to all flags other than CF must be ignored.
  regs->flags = 0xfffe;
}

__attribute__((target("arch=i386")))
void wide(ia16_dispatched_far_regs32_ptr_t regs) {
  check_entry(__builtin_ia16_read_sp(), regs->flags);
#if WIDE_TEST
  if (regs->eax == 0x11220040UL) {
    word cs = __builtin_ia16_read_cs();
    if (regs->ebx != 0x22330050UL || regs->ecx != 0x33440060UL ||
        regs->edx != 0x44550070UL || regs->esi != 0x55660080UL ||
        regs->edi != 0x66770090UL || regs->ebp != 0x778800a0UL ||
        regs->ds != cs + 1 || regs->es != cs + 2 ||
        regs->fs != cs + 3 || regs->gs != cs + 4 || (regs->flags & 0x0ed5) != 0x0cd4)
      finish(5);
    regs->eax = (regs->eax & 0xffff0000UL) | 0x1234;
    regs->edx = 0xddeeffaaUL;
    regs->ds = regs->es = regs->fs = regs->gs = 0;
    regs->flags = 1;
    ++wide_checks;
    return;
  }
#endif
  word depth = control.active_depth;
  if ((word)regs->eax == 1) {
    __ia16_regs nested;
    dword input = regs->eax;
    call_word(1, &nested);
    if (control.active_depth != depth || regs->eax != input ||
        (word)regs->ebx != 0x2165 ||
        nested.ax != (depth == 4 ? 1 : 42) ||
        (nested.flags & 1) != (depth == 4))
      finish(6);
  }
  regs->eax = (regs->eax & 0xffff0000UL) | 42;
  regs->flags = 0xfffe;
}

[[clang::ia16_dispatched_far_entry(control, slots_top, Stride, legacy, wide)]]
void dispatch(void) {}

#if WIDE_TEST
__attribute__((target("arch=i386"))) static void check_full(void) {
  word cs = __builtin_ia16_read_cs();
  word ss = cs + 1;
  word sp = (word)&foreign_stack[128] - 16;
  foreign_stack[128] = 0xa55a;
  foreign_stack[96] = 0x35ac;
  ia16_realmode_regs32_t result = {
      0x11220040UL, 0x22330050UL, 0x33440060UL, 0x44550070UL,
      0x55660080UL, 0x66770090UL, 0x778800a0UL,
      cs + 1, cs + 2, cs + 3, cs + 4, 0x0cd4};
  const word old_ss = __builtin_ia16_read_ss();
  const word old_sp = __builtin_ia16_read_sp();
  __ia16_farcall32_on_stack(target(), ss, sp, (const word *)0, 0, &result);
  if (wide_checks != 1 || result.eax != 0x11221234UL ||
      result.ebx != 0x22330050UL || result.ecx != 0x33440060UL ||
      result.edx != 0xddeeffaaUL || result.esi != 0x55660080UL ||
      result.edi != 0x66770090UL || result.ebp != 0x778800a0UL ||
      result.ds != cs + 1 || result.es != cs + 2 ||
      result.fs != cs + 3 || result.gs != cs + 4 ||
      (result.flags & 0x0ed5) != 0x0cd5 ||
      !(result.flags & 1) ||
      __builtin_ia16_read_ss() != old_ss || __builtin_ia16_read_sp() != old_sp ||
      foreign_stack[0] != 0x1234 || foreign_stack[255] != 0x5678 ||
      foreign_stack[96] != 0x35ac || foreign_stack[128] != 0xa55a)
    finish(7);
}
#endif

[[noreturn, gnu::section(".start")]] void _start(void) {
  __builtin_ia16_cli();
  __builtin_ia16_outb(0x21, 0xff);
  for (word i = 0; i != 4; ++i)
    slots_bottom[i * (Stride / 2)] = 0x5ad3;
  control.cpu386 = WIDE_TEST;
  __ia16_regs result;
  call_word(0, &result);
  if (result.ax != 42 || result.flags & 0x0201 || last_flags & 0x0200)
    finish(8);

  __builtin_ia16_sti();
  call_word(0, &result);
  if (result.ax != 42 || (result.flags & 0x0201) != 0x0200 ||
      !(last_flags & 0x0200) || !(__ia16_read_flags() & 0x0200))
    finish(9);

  call_word(1, &result);
  if (result.ax != 42 || (result.flags & 0x0201) != 0x0200 ||
      deepest != IA16_DISPATCHED_FAR_MAX_DEPTH || visits != 6 ||
      control.active_depth != 0 || legacy_visits != (WIDE_TEST ? 0 : 6))
    finish(10);
  for (word i = 0; i != 4; ++i)
    if (slots_bottom[i * (Stride / 2)] != 0x5ad3)
      finish(11);
#if WIDE_TEST
  check_full();
#endif
  finish(0);
}
