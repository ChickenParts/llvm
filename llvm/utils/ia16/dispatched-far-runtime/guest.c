// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

typedef unsigned short word;
typedef unsigned long dword;
enum { Stride = 512 };
enum { IRQ_OUTER_REQUEST = 0x7a, IRQ_NESTED_REQUEST = 0x6b };

volatile ia16_dispatched_far_control_t control = {0};
extern word slots_bottom[], slots_top[], entry_offset[];
typedef volatile dword __attribute__((address_space(3))) *ivt_pointer;
static volatile word visits, deepest, last_flags, legacy_visits;
static volatile word irq_ticks, irq_stage, irq_depth_before, irq_depth_after;
static volatile word irq_guard_addr_before, irq_guard_addr_after;
static volatile word irq_frame_flags, irq_live_flags;
static volatile unsigned char irq_original_master_mask;
#if WIDE_TEST
static volatile word full_nested_stacks[4][160];
#endif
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
  const word expected_overflow = mode == 1 && control.active_depth == 4;
  word cs = load_segment();
  __ia16_regs supplied = {
      mode, 0x2165, 0x3276, 0x4387, 0x5498, 0x65a9, 0x76ba, cs, cs + 2, 0};
  volatile word guard = 0x5d46;
  __ia16_farcall(target(), &supplied);
  if (guard != 0x5d46)
    finish(1);
#if OVERFLOW_TEST
  const word expected_bx = expected_overflow ? 0x2180 : 0x2165;
#else
  const word expected_bx = 0x2165;
#endif
  if (supplied.bx != expected_bx ||
      supplied.cx != 0x3276 ||
      supplied.dx != 0x4387 || supplied.si != 0x5498 ||
      supplied.di != 0x65a9 || supplied.bp != 0x76ba ||
      supplied.ds != cs || supplied.es != cs + 2)
    finish(2);
  if (expected_overflow &&
#if OVERFLOW_TEST
      (supplied.ax != 0 ||
#else
      (supplied.ax != 1 ||
#endif
       !(supplied.flags & 1)))
    finish(12);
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

[[gnu::interrupt]] void irq0(ia16_interrupt_frame_ptr_t frame) {
  volatile word guard = 0x96a5;
  irq_depth_before = control.active_depth;
  irq_guard_addr_before = (word)&guard;
  irq_frame_flags = frame->flags;
  irq_live_flags = __builtin_ia16_read_flags();
  if (irq_stage != 2 || irq_depth_before != 1 ||
      !(irq_frame_flags & 0x0200) || (irq_live_flags & 0x0200))
    finish(13);

  __ia16_regs nested;
  call_word(IRQ_NESTED_REQUEST, &nested);
  irq_guard_addr_after = (word)&guard;
  irq_depth_after = control.active_depth;
  if (guard != 0x96a5 || irq_guard_addr_after != irq_guard_addr_before ||
      irq_depth_after != 1 || nested.ax != 0x5a6b || (nested.flags & 1))
    finish(14);

  ++irq_ticks;
  irq_stage = 3;
  __builtin_ia16_outb(0x21, irq_original_master_mask | 1);
  __builtin_ia16_outb(0x20, 0x20);
}

void legacy(ia16_dispatched_far_regs16_ptr_t regs) {
  word marker;
  check_entry((word)&marker, regs->flags);
  ++legacy_visits;
  word depth = control.active_depth;
  if (regs->ax == IRQ_NESTED_REQUEST) {
    if (depth != 2 || irq_stage != 2 || (regs->flags & 0x0200))
      finish(15);
    regs->ax = 0x5a6b;
    regs->flags &= (word)~1;
    return;
  }
  if (regs->ax == IRQ_OUTER_REQUEST) {
    const word saved_ax = regs->ax;
    const word saved_bx = regs->bx;
    const word saved_cx = regs->cx;
    const word saved_dx = regs->dx;
    const word saved_si = regs->si;
    const word saved_di = regs->di;
    const word saved_bp = regs->bp;
    const word saved_flags = regs->flags;
    volatile word guard = 0x39c7;
    if (depth != 1 || irq_stage != 1 || (saved_flags & 0x0200))
      finish(16);
    irq_original_master_mask = __builtin_ia16_inb(0x21);
    __builtin_ia16_outb(0x21, irq_original_master_mask & (unsigned char)~1);
    irq_stage = 2;
    __builtin_ia16_sti();
    // IRQ0 masks itself, so it must not race with a subsequent HLT.
    while (!irq_ticks)
      continue;
    __builtin_ia16_cli();
    if (guard != 0x39c7 || irq_stage != 3 || irq_ticks != 1 ||
        control.active_depth != depth || regs->ax != saved_ax ||
        regs->bx != saved_bx || regs->cx != saved_cx || regs->dx != saved_dx ||
        regs->si != saved_si || regs->di != saved_di || regs->bp != saved_bp ||
        regs->flags != saved_flags)
      finish(17);
    irq_stage = 4;
    regs->ax = 0x4455;
    regs->flags |= 1;
    return;
  }
  if (regs->ax == 1) {
    __ia16_regs nested;
    call_word(1, &nested);
    if (control.active_depth != depth || regs->ax != 1 || regs->bx != 0x2165 ||
#if OVERFLOW_TEST
        nested.ax != (depth == 4 ? 0 : 42) ||
#else
        nested.ax != (depth == 4 ? 1 : 42) ||
#endif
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
  if ((regs->eax & 0xffffUL) == IRQ_NESTED_REQUEST) {
    if (depth != 2 || irq_stage != 2 || (regs->flags & 0x0200))
      finish(18);
    regs->eax = (regs->eax & 0xffff0000UL) | 0x5a6b;
    regs->flags &= (word)~1;
    return;
  }
  if ((regs->eax & 0xffffUL) == IRQ_OUTER_REQUEST) {
    const dword saved_eax = regs->eax;
    const dword saved_ebx = regs->ebx;
    const dword saved_ecx = regs->ecx;
    const dword saved_edx = regs->edx;
    const dword saved_esi = regs->esi;
    const dword saved_edi = regs->edi;
    const dword saved_ebp = regs->ebp;
    const word saved_flags = regs->flags;
    volatile word guard = 0x39c7;
    if (depth != 1 || irq_stage != 1 || (saved_flags & 0x0200))
      finish(19);
    irq_original_master_mask = __builtin_ia16_inb(0x21);
    __builtin_ia16_outb(0x21, irq_original_master_mask & (unsigned char)~1);
    irq_stage = 2;
    __builtin_ia16_sti();
    while (!irq_ticks)
      continue;
    __builtin_ia16_cli();
    if (guard != 0x39c7 || irq_stage != 3 || irq_ticks != 1 ||
        control.active_depth != depth || regs->eax != saved_eax ||
        regs->ebx != saved_ebx || regs->ecx != saved_ecx ||
        regs->edx != saved_edx || regs->esi != saved_esi ||
        regs->edi != saved_edi || regs->ebp != saved_ebp ||
        regs->flags != saved_flags)
      finish(20);
    irq_stage = 4;
    regs->eax = (regs->eax & 0xffff0000UL) | 0x4455;
    regs->flags |= 1;
    return;
  }
#if WIDE_TEST
  if (regs->eax == 0xface0001UL) {
    const word nested_ds = regs->ds;
    const word nested_es = regs->es;
    const word nested_fs = regs->fs;
    const word nested_gs = regs->gs;
    ia16_realmode_regs32_t nested = {
        0xface0001UL, 0xc3d40065UL, 0x9abc0077UL, 0xdef00088UL,
        0x12340099UL, 0x567800aaUL, 0x9abc00bbUL,
        nested_ds, nested_es, nested_fs, nested_gs, 0x0cd4};
    const word stack_index = depth - 1;
    const word sp = (word)&full_nested_stacks[stack_index][128];
    __ia16_farcall32_on_stack(target(), load_segment(), sp, (const word *)0,
                              0, &nested);
    if (control.active_depth != depth)
      finish(21);
    if (full_nested_stacks[stack_index][0] != 0x6a31 ||
        full_nested_stacks[stack_index][64] != 0x6a32 ||
        full_nested_stacks[stack_index][159] != 0x6a33)
      finish(22);
    if (depth == 4) {
#if OVERFLOW_TEST
      if (nested.eax != 0xface0000UL || nested.ebx != 0xc3d40080UL ||
          nested.ecx != 0x9abc0077UL || nested.edx != 0xdef00088UL ||
          nested.esi != 0x12340099UL || nested.edi != 0x567800aaUL ||
          nested.ebp != 0x9abc00bbUL ||
          nested.ds != nested_ds || nested.es != nested_es ||
          nested.fs != nested_fs || nested.gs != nested_gs ||
          (nested.flags & 0x0ed5) != 0x0cd5)
#else
      if (nested.eax != 0xface0001UL || nested.ebx != 0xc3d40065UL ||
          nested.ecx != 0x9abc0077UL || nested.edx != 0xdef00088UL ||
          nested.esi != 0x12340099UL || nested.edi != 0x567800aaUL ||
          nested.ebp != 0x9abc00bbUL ||
          nested.ds != nested_ds || nested.es != nested_es ||
          nested.fs != nested_fs || nested.gs != nested_gs ||
          (nested.flags & 0x0ed5) != 0x0cd5)
#endif
        finish(22);
    } else if (nested.eax != 0xface002aUL || nested.ebx != 0xc3d40065UL ||
               nested.ecx != 0x9abc0077UL || nested.edx != 0xdef00088UL ||
               nested.esi != 0x12340099UL || nested.edi != 0x567800aaUL ||
               nested.ebp != 0x9abc00bbUL || nested.ds != nested_ds ||
               nested.es != nested_es || nested.fs != nested_fs ||
               nested.gs != nested_gs ||
               (nested.flags & 0x0ed5) != 0x0cd4) {
      finish(23);
    }
    regs->eax = (regs->eax & 0xffff0000UL) | 42;
    regs->flags &= (word)~1;
    return;
  }
#endif
  if ((word)regs->eax == 1) {
    __ia16_regs nested;
    dword input = regs->eax;
    call_word(1, &nested);
    if (control.active_depth != depth || regs->eax != input ||
        (word)regs->ebx != 0x2165 ||
#if OVERFLOW_TEST
        nested.ax != (depth == 4 ? 0 : 42) ||
#else
        nested.ax != (depth == 4 ? 1 : 42) ||
#endif
        (nested.flags & 1) != (depth == 4))
      finish(6);
  }
  regs->eax = (regs->eax & 0xffff0000UL) | 42;
  regs->flags = 0xfffe;
}

#if OVERFLOW_TEST
[[clang::ia16_dispatched_far_entry(control, slots_top, Stride, legacy, wide,
                                  0x80)]]
#else
[[clang::ia16_dispatched_far_entry(control, slots_top, Stride, legacy, wide)]]
#endif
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

  ia16_realmode_regs32_t overflow_result = {
      0xface0001UL, 0x11223365UL, 0x22334477UL, 0x33445588UL,
      0x44556699UL, 0x556677aaUL, 0x667788bbUL,
      cs + 1, cs + 2, cs + 3, cs + 4, 0x0cd4};
  __ia16_farcall32_on_stack(target(), ss, sp, (const word *)0, 0,
                            &overflow_result);
  if (overflow_result.eax != 0xface002aUL ||
      overflow_result.ebx != 0x11223365UL ||
      overflow_result.ecx != 0x22334477UL ||
      overflow_result.edx != 0x33445588UL ||
      overflow_result.esi != 0x44556699UL ||
      overflow_result.edi != 0x556677aaUL ||
      overflow_result.ebp != 0x667788bbUL ||
      (overflow_result.flags & 0x0ed5) != 0x0cd4 ||
      __builtin_ia16_read_ss() != old_ss || __builtin_ia16_read_sp() != old_sp)
    finish(24);
}
#endif

[[noreturn, gnu::section(".start")]] void _start(void) {
  __builtin_ia16_cli();
  __builtin_ia16_outb(0x21, 0xff);
  for (word i = 0; i != 4; ++i)
    slots_bottom[i * (Stride / 2)] = 0x5ad3;
#if WIDE_TEST
  for (word i = 0; i != 4; ++i) {
    full_nested_stacks[i][0] = 0x6a31;
    full_nested_stacks[i][64] = 0x6a32;
    full_nested_stacks[i][159] = 0x6a33;
  }
#endif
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

  __builtin_ia16_cli();
  const word cs = load_segment();
  const ivt_pointer vectors = (ivt_pointer)0x20;
  const dword old_irq0 = vectors[0];
  irq_original_master_mask = __builtin_ia16_inb(0x21);
  irq_ticks = 0;
  irq_stage = 1;
  vectors[0] = ((dword)cs << 16) | (word)irq0;
  call_word(IRQ_OUTER_REQUEST, &result);
  __builtin_ia16_cli();
  vectors[0] = old_irq0;
  __builtin_ia16_outb(0x21, irq_original_master_mask);
  if (result.ax != 0x4455 || (result.flags & 0x0201) != 1 || irq_ticks != 1 ||
      irq_stage != 4 || irq_depth_before != 1 || irq_depth_after != 1 ||
      irq_guard_addr_before != irq_guard_addr_after ||
      !(irq_frame_flags & 0x0200) ||
      (irq_live_flags & 0x0200) || control.active_depth != 0)
    finish(25);
  for (word i = 0; i != 4; ++i)
    if (slots_bottom[i * (Stride / 2)] != 0x5ad3)
      finish(26);
  finish(0);
}
