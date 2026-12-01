// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

typedef unsigned short word;
typedef __ia16_u32 dword;
typedef volatile word __attribute__((address_space(2))) *stack_words;
typedef volatile dword __attribute__((address_space(3))) *ivt_pointer;

enum { FIRST_VECTOR = 0x60, STACK_INDEX = 220, SEGMENT_BIAS = 4 };

static volatile word foreign_stack[256];
static const word image[] = {0x1928, 0x3746, 0x5564};

#ifdef REFLECT_ORACLE
volatile word oracle_release;
#define RETURN_HIGH_MASK 0xa5a50000UL
#define RETURN_SEGMENT_BIAS 4
#else
#define RETURN_HIGH_MASK 0UL
#define RETURN_SEGMENT_BIAS 0
#endif

static __attribute__((always_inline, noreturn)) inline void finish(word code) {
  __builtin_ia16_outb(0xf4, code);
  for (;;)
    __builtin_ia16_hlt();
}

static __attribute__((always_inline)) inline void
handle(ia16_interrupt_frame_ptr_t frame, ia16_saved_registers_ptr_t saved,
       word variant, word cs) {
  const word flags = 0x0303 | (variant ? 0x0040 : 0);
  stack_words words = (stack_words)frame;
  // Live IF/TF must be clear even though both were set in the IRET frame.
  // Clear the saved TF before returning to avoid a real single-step trap.
  if ((__ia16_read_flags() & 0x0300) != 0 || words[2] != flags || !words[0] ||
      words[1] != cs)
    finish(2);
  if (__builtin_ia16_read_ss() != cs + SEGMENT_BIAS ||
      (word)words != (word)(foreign_stack + STACK_INDEX) -
                         16 * SEGMENT_BIAS - 6)
    finish(10);
  if (!variant &&
      (words[3] != 0x1928 || words[4] != 0x3746 || words[5] != 0x5564))
    finish(3);
  if (variant && (words[3] != 0x7b00 || words[4] != 0x7b01))
    finish(4);
  if (saved->ax != 0x0011 || saved->bx != 0x0022 || saved->cx != 0x0033 ||
      saved->dx != 0x0044 || saved->si != 0x0055 || saved->di != 0x0066 ||
      saved->bp != 0x0077 || saved->ds != cs + 1 || saved->es != cs + 2)
    finish(5);

  saved->ax = 0x1110 + variant;
  saved->bx = 0x2220 + variant;
  saved->cx = 0x3330 + variant;
  saved->dx = 0x4440 + variant;
  saved->si = 0x5550 + variant;
  saved->di = 0x6660 + variant;
  saved->bp = 0x7770 + variant;
  saved->ds = cs + 7;
  saved->es = cs + 8;
  words[2] = (flags & ~0x0101) | 0x0400;
}

[[gnu::interrupt]] void first(ia16_interrupt_frame_ptr_t frame) {
  handle(frame, ia16_interrupt_registers(), 0, __builtin_ia16_read_cs());
}

[[gnu::interrupt]] void second(ia16_interrupt_frame_ptr_t frame) {
  handle(frame, ia16_interrupt_registers(), 1, __builtin_ia16_read_cs());
}

static __attribute__((noinline)) void check_call(word cs, word variant,
                                                 word enabled) {
  volatile word guard = 0x7059;
  const word ss = cs + SEGMENT_BIAS;
  const word sp = (word)(foreign_stack + STACK_INDEX) - 16 * SEGMENT_BIAS;
  ia16_realmode_regs32_t regs = {
      0x11110011UL, 0x22220022UL, 0x33330033UL, 0x44440044UL,
      0x55550055UL, 0x66660066UL, 0x77770077UL,
      cs + 1, cs + 2, cs + 5, cs + 6, variant ? 0x0343 : 0x0303,
  };
  for (word i = 0; i != 4; ++i)
    foreign_stack[STACK_INDEX + i] = 0x7b00 + i;
  foreign_stack[0] = 0x5142;
  foreign_stack[255] = 0x6374;

  if (enabled)
    __builtin_ia16_sti();
  else
    __builtin_ia16_cli();
  const dword target = *(ivt_pointer)(4UL * (FIRST_VECTOR + variant));
  word old_sp = __builtin_ia16_read_sp();
  word old_ds = __builtin_ia16_read_ds();
  word old_es = __builtin_ia16_read_es();
  __ia16_intrchain32_on_stack(target, ss, sp, variant ? (const word *)0 : image,
                                variant ? 0 : 3, &regs);
  word returned_flags = __ia16_read_flags();
  if (__builtin_ia16_read_ss() != cs || __builtin_ia16_read_sp() != old_sp)
    finish(6);
  if (__builtin_ia16_read_ds() != old_ds || __builtin_ia16_read_es() != old_es)
    finish(12);
  if (guard != 0x7059 ||
      (returned_flags & 0x0600) != (enabled ? 0x0200 : 0))
    finish(14);

  if (regs.eax != (0x11111110UL ^ RETURN_HIGH_MASK) + variant ||
      regs.ebx != (0x22222220UL ^ RETURN_HIGH_MASK) + variant ||
      regs.ecx != (0x33333330UL ^ RETURN_HIGH_MASK) + variant ||
      regs.edx != (0x44444440UL ^ RETURN_HIGH_MASK) + variant ||
      regs.esi != (0x55555550UL ^ RETURN_HIGH_MASK) + variant ||
      regs.edi != (0x66666660UL ^ RETURN_HIGH_MASK) + variant ||
#ifdef REFLECT_NEGATIVE
      regs.ebp != 0x77777770UL + variant + 1)
    finish(13);
#else
      regs.ebp != (0x77777770UL ^ RETURN_HIGH_MASK) + variant)
    finish(7);
#endif
  if (regs.ds != cs + 7 || regs.es != cs + 8 ||
      regs.fs != cs + 5 + RETURN_SEGMENT_BIAS ||
      regs.gs != cs + 6 + RETURN_SEGMENT_BIAS ||
      regs.flags != (variant ? 0x0642 : 0x0602))
    finish(8);
  if (foreign_stack[0] != 0x5142 || foreign_stack[255] != 0x6374 ||
      foreign_stack[STACK_INDEX + 3] != 0x7b03)
    finish(9);
  for (word i = 0; i != 3; ++i)
    if (foreign_stack[STACK_INDEX + i] != (variant ? 0x7b00 + i : image[i]))
      finish(9);
}

[[noreturn, gnu::section(".start")]] void _start(void) {
  const word original_flags = __ia16_read_flags();
  __builtin_ia16_cli();
  const unsigned char master_mask = __builtin_ia16_inb(0x21);
  const unsigned char slave_mask = __builtin_ia16_inb(0xa1);
  __builtin_ia16_outb(0x21, 0xff);
  __builtin_ia16_outb(0xa1, 0xff);
  word cs = __builtin_ia16_read_cs();
  const ivt_pointer vectors = (ivt_pointer)(4UL * FIRST_VECTOR);
  const dword old_first = vectors[0];
  const dword old_second = vectors[1];
  vectors[0] = ((dword)cs << 16) | (word)first;
  vectors[1] = ((dword)cs << 16) | (word)second;
#ifdef REFLECT_ORACLE
  oracle_release = 0;
#endif
  __builtin_ia16_outb(0xe9, 'S');
#ifdef REFLECT_ORACLE
  for (word shift = 16; shift != 0;) {
    shift -= 4;
    word digit = (cs >> shift) & 15;
    __builtin_ia16_outb(0xe9, digit < 10 ? '0' + digit : 'a' + digit - 10);
  }
  __builtin_ia16_outb(0xe9, '\n');
  while (!oracle_release) {
  }
#endif
  check_call(cs, 0, 0);
  __builtin_ia16_outb(0xe9, '0');
  check_call(cs, 1, 1);
  __builtin_ia16_outb(0xe9, '1');
  check_call(cs, 0, 1);
  __builtin_ia16_outb(0xe9, '2');
  check_call(cs, 1, 0);
  __builtin_ia16_outb(0xe9, '3');
  __builtin_ia16_cli();
  vectors[0] = old_first;
  vectors[1] = old_second;
  __builtin_ia16_outb(0xa1, slave_mask);
  __builtin_ia16_outb(0x21, master_mask);
  if (original_flags & 0x0200)
    __builtin_ia16_sti();
  __builtin_ia16_outb(0xe9, 'R');
  __ia16_intcall_ax(0x21, 0x4c00);
  finish(11);
}
