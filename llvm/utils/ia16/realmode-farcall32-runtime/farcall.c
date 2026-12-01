// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

typedef unsigned short word;
typedef __ia16_u32 dword;
typedef volatile dword __attribute__((address_space(3))) *ivt_pointer;
extern word _debug_stack_bottom[], _debug_stack_top[];
extern word _debug_stack_scratch[6];

enum { STACK_INDEX = 96, SEGMENT_BIAS = 4, STACK_WORDS = 256 };

static volatile word foreign_stack[STACK_WORDS] = {
    [0] = 0x5142, [STACK_WORDS - 1] = 0x6374};
static const word first_words[] = {0x1928, 0x3746, 0x5564, 0x7382};
static const dword expected_output[2][7] = {
    {0xa5a50011UL, 0xa5a50022UL, 0xa5a50033UL, 0xa5a50044UL,
     0xa5a50055UL, 0xa5a50066UL, 0xa5a50077UL},
    {0x5a5a1011UL, 0x5a5a1022UL, 0x5a5a1033UL, 0x5a5a1044UL,
     0x5a5a1055UL, 0x5a5a1066UL, 0x5a5a1077UL},
};
static const word returned_flags[2] = {0x0703, 0x0502};
static volatile word expected_ss;
static volatile word expected_sp;
static volatile word expected_count;
static volatile word expected_code_segment;
static volatile word target_calls;
static volatile word active_variant;
static volatile word debug_traps;
static volatile word debug_error;
static volatile word first_debug_ip;
static volatile word oracle_release;

static __attribute__((always_inline, noreturn)) inline void finish(word code) {
  __builtin_ia16_outb(0xe9, 'F');
  __builtin_ia16_outb(0xe9, '0' + code);
  __builtin_ia16_outb(0xf4, code);
  for (;;)
    __builtin_ia16_hlt();
}

[[gnu::interrupt, clang::ia16_loadds,
  clang::ia16_private_stack(_debug_stack_bottom, _debug_stack_top,
                            _debug_stack_scratch)]]
__attribute__((target("arch=8086,no-x87")))
void single_step_handler(ia16_interrupt_frame_ptr_t frame) {
  const word step = ++debug_traps;
  const word wanted = returned_flags[active_variant];
  if (frame->flags != wanted || frame->cs != expected_code_segment)
    debug_error = 11;
  if (step & 1)
    first_debug_ip = frame->ip;
  else {
    if (frame->ip != first_debug_ip + 1)
      debug_error = 12;
    frame->flags &= (word)~0x0100;
  }
}

[[clang::ia16_far, gnu::noinline, gnu::used]] void far_target(void) {
  if (__builtin_ia16_read_ss() != expected_ss)
    finish(2);
  for (word i = 0; i != expected_count; ++i) {
    const word got = __builtin_ia16_far_load_i16(expected_ss,
                                                 expected_sp + 2 * i);
    const word want = expected_count == 4 ? first_words[i] : 0x7b00 + i;
    if (got != want)
      finish(3);
  }
  ++target_calls;
}

static __attribute__((noinline)) void check_call(word cs, word variant) {
  volatile word guard = 0x7059;
  const word ss = cs + SEGMENT_BIAS;
  const word sp = (word)(foreign_stack + STACK_INDEX) - 16 * SEGMENT_BIAS;
  const word count = variant ? 0 : 4;
  // The far-text relocation is relative to this paragraph-aligned COM section.
  // Add the runtime load CS to its section paragraph to form the target CS.
  const unsigned long target_address = (unsigned long)far_target;
  const dword target = __builtin_ia16_mkfp(
      cs + __builtin_ia16_segment(target_address),
      __builtin_ia16_offset(target_address));
  ia16_realmode_regs32_t regs = {
      0x11110011UL, 0x22220022UL, 0x33330033UL, 0x44440044UL,
      0x55550055UL, 0x66660066UL, 0x77770077UL,
      cs, cs + 2, cs + 5, cs + 6, 0x0fd5,
  };
  for (word i = 0; i != 5; ++i)
    foreign_stack[STACK_INDEX + i] = 0x7b00 + i;
  expected_ss = ss;
  expected_sp = sp;
  expected_count = count;
  active_variant = variant;
  const word old_ss = __builtin_ia16_read_ss();
  const word old_sp = __builtin_ia16_read_sp();
  const word old_ds = __builtin_ia16_read_ds();
  const word old_es = __builtin_ia16_read_es();

  __ia16_farcall32_on_stack(target, ss, sp, variant ? (const word *)0
                                                   : first_words,
                            count, &regs);
  const word resumed_flags = __ia16_read_flags();

  if (debug_error)
    finish(debug_error);
  if (__builtin_ia16_read_ss() != old_ss ||
      __builtin_ia16_read_sp() != old_sp ||
      __builtin_ia16_read_ds() != old_ds ||
      __builtin_ia16_read_es() != old_es ||
      (resumed_flags & 0x0600) != 0x0200)
    finish(4);
  if (guard != 0x7059 || target_calls != variant + 1)
    finish(5);
  if (regs.eax != expected_output[variant][0] ||
      regs.ebx != expected_output[variant][1] ||
      regs.ecx != expected_output[variant][2] ||
      regs.edx != expected_output[variant][3] ||
      regs.esi != expected_output[variant][4] ||
      regs.edi != expected_output[variant][5] ||
      regs.ebp != expected_output[variant][6])
    finish(6);
  if (regs.ds != cs + 7 + variant || regs.es != cs + 8 + variant ||
      regs.fs != cs + 9 + variant || regs.gs != cs + 10 + variant ||
      regs.flags != returned_flags[variant])
    finish(7);
  if (foreign_stack[0] != 0x5142 ||
      foreign_stack[STACK_WORDS - 1] != 0x6374 ||
      foreign_stack[STACK_INDEX + 4] != 0x7b04)
    finish(8);
  for (word i = 0; i != 4; ++i)
    if (foreign_stack[STACK_INDEX + i] !=
        (variant ? 0x7b00 + i : first_words[i]))
      finish(9);
}

[[noreturn, gnu::section(".start")]] void _start(void) {
  const word original_flags = __ia16_read_flags();
  __builtin_ia16_cli();
  const unsigned char master_mask = __builtin_ia16_inb(0x21);
  const unsigned char slave_mask = __builtin_ia16_inb(0xa1);
  __builtin_ia16_outb(0x21, 0xff);
  __builtin_ia16_outb(0xa1, 0xff);
  const word cs = __builtin_ia16_read_cs();
  expected_code_segment = cs;
  ivt_pointer debug_vector = (ivt_pointer)4;
  const dword old_debug_vector = debug_vector[0];
  debug_vector[0] = ((dword)cs << 16) | (word)single_step_handler;
  target_calls = 0;
  debug_traps = 0;
  debug_error = 0;
  oracle_release = 0;
  __builtin_ia16_outb(0xe9, 'S');
  for (word shift = 16; shift != 0;) {
    shift -= 4;
    const word digit = (cs >> shift) & 15;
    __builtin_ia16_outb(0xe9, digit < 10 ? '0' + digit : 'a' + digit - 10);
  }
  __builtin_ia16_outb(0xe9, '\n');
  while (!oracle_release) {
  }

  __builtin_ia16_sti();
  check_call(cs, 0);
  __builtin_ia16_outb(0xe9, '0');
  check_call(cs, 1);
  __builtin_ia16_outb(0xe9, '1');
  if (debug_traps != 4)
    finish(13);

  __builtin_ia16_cli();
  debug_vector[0] = old_debug_vector;
  __builtin_ia16_outb(0x21, master_mask);
  __builtin_ia16_outb(0xa1, slave_mask);
  if (original_flags & 0x0200)
    __builtin_ia16_sti();
  __builtin_ia16_outb(0xe9, 'R');
  __ia16_intcall_ax(0x21, 0x4c00);
  finish(10);
}
