// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

typedef unsigned short word;
typedef __ia16_u32 dword;

enum {
  MonitorCode = 8, MonitorData = 16, CallerStack = 24, TargetCode = 32,
  TargetStack16 = 40, TargetStack32 = 48, HighTargetCode = 56,
  HighTargetStack = 64, StackOffset = 0x2000, StackTop = StackOffset + 512
};

static unsigned char gdt[9 * 8] __attribute__((aligned(8)));
static unsigned char idt[0x31 * 8] __attribute__((aligned(8)));
static volatile word stack16[512], stack32[512], stack_high[512];
static const word args[] = {0x12ef, 0x30a5};
static volatile word expected_ss, target_visits, interrupt_visits, target_scratch;

static void descriptor(word selector, dword base, unsigned char access,
                       unsigned char flags) {
  unsigned char *entry = gdt + selector;
  entry[0] = entry[1] = 0xff;
  entry[2] = base;
  entry[3] = base >> 8;
  entry[4] = base >> 16;
  entry[5] = access;
  entry[6] = flags;
  entry[7] = base >> 24;
}

static void emit(const char *s) {
  while (*s)
    __builtin_ia16_outb(0xe9, *s++);
}

[[noreturn]] static void fail(void) {
  emit("PM_FARCALL_FAIL\n");
  __builtin_ia16_outb(0xf4, 1);
  for (;;)
    __builtin_ia16_hlt();
}

[[gnu::interrupt]] static void observe_stack(ia16_interrupt_frame_ptr_t frame) {
  (void)frame;
  interrupt_visits += __builtin_ia16_read_ss() == expected_ss;
}

[[clang::ia16_far, gnu::noinline, gnu::used]]
word pm_far_target(word left, word right) {
  volatile word local = left ^ right;
  if (__builtin_ia16_read_ss() != expected_ss || local != 0x224a ||
      (__ia16_read_flags() & 0x0200))
    return 0;
  // The interrupt trace records full ESP before the CPU pushes the frame.
  __builtin_ia16_int(0x30);
  target_scratch = local;
  ++target_visits;
  return local;
}

// A high B=1 stack needs a target without 16-bit-addressed locals or args.
[[clang::ia16_far, gnu::noinline, gnu::used]]
word pm_far_leaf(void) {
  __builtin_ia16_int(0x30);
  ++target_visits;
  return 0x1234;
}

[[gnu::noinline]] static void check_stack(word selector, dword esp) {
  volatile ia16_realmode_regs32_t regs;
  regs.eax = 0x01234567UL;
  regs.ebx = 0x22334455UL;
  regs.ecx = 0;
  regs.edx = 0;
  regs.esi = 0x55667788UL;
  regs.edi = 0x66778899UL;
  regs.ebp = 0x778899aaUL;
  regs.ds = MonitorData;
  regs.es = MonitorData;
  regs.fs = TargetStack16;
  regs.gs = TargetStack32;
  regs.flags = 0x0202;
  word old_sp = __builtin_ia16_read_sp();
  word old_if = __ia16_read_flags() & 0x0200;
  const int high_stack = selector == HighTargetStack;
  dword target = high_stack ? __builtin_ia16_mkfp(
                                 HighTargetCode,
                                 __builtin_ia16_offset((dword)pm_far_leaf))
                           : __builtin_ia16_mkfp(
                                 TargetCode,
                                 __builtin_ia16_offset((dword)pm_far_target));
  expected_ss = selector;
  __builtin_ia16_int(0x30);
  if (high_stack)
    __ia16_farcall32_on_pm_stack(target, selector, esp, (const word *)0, 0, &regs);
  else
    __ia16_farcall32_on_pm_stack(target, selector, esp, args, 2, &regs);
  __builtin_ia16_int(0x30);
  if (__builtin_ia16_read_ss() != CallerStack ||
      __builtin_ia16_read_sp() != old_sp ||
      (__ia16_read_flags() & 0x0600) != old_if ||
      (word)regs.eax != (high_stack ? 0x1234 : 0x224a) ||
      (!high_stack && target_scratch != 0x224a) ||
      regs.ebx != 0x22334455UL || regs.esi != 0x55667788UL ||
      regs.edi != 0x66778899UL || regs.ebp != 0x778899aaUL ||
      regs.ds != MonitorData || regs.es != MonitorData ||
      regs.fs != TargetStack16 || regs.gs != TargetStack32)
    fail();
}

[[noreturn, gnu::section(".start")]] void _start(void) {
  ia16_mode_segments_t real = __ia16_read_mode_segments();
  word old_flags = __ia16_read_flags();
  unsigned char master = __builtin_ia16_inb(0x21);
  unsigned char slave = __builtin_ia16_inb(0xa1);
  __builtin_ia16_cli();
  __builtin_ia16_outb(0x21, 0xff);
  __builtin_ia16_outb(0xa1, 0xff);
  __builtin_ia16_outb(0x70, 0x80);
  dword code = (dword)real.cs << 4;
  dword data = (dword)real.ds << 4;
  dword far_base = (dword)__builtin_ia16_segment((dword)pm_far_target) << 4;
  descriptor(MonitorCode, code, 0x9b, 0);
  descriptor(MonitorData, data, 0x93, 0);
  descriptor(CallerStack, (dword)real.ss << 4, 0x93, 0);
  descriptor(TargetCode, code + far_base, 0x9b, 0);
  descriptor(TargetStack16, data + (word)stack16 - StackOffset, 0x93, 0);
  descriptor(TargetStack32, data + (word)stack32 - StackOffset, 0x93, 0x40);
  dword leaf_base = (dword)__builtin_ia16_segment((dword)pm_far_leaf) << 4;
  descriptor(HighTargetCode, code + leaf_base, 0x9b, 0);
  descriptor(HighTargetStack, data + (word)stack_high - 0x10000UL - StackOffset,
             0x93, 0x41);
  stack16[0] = stack32[0] = stack_high[0] = 0x4567;
  stack16[511] = stack32[511] = stack_high[511] = 0xcdef;
  target_visits = interrupt_visits = 0;

  ia16_descriptor_table_t old_gdt, old_idt;
  __ia16_sgdt(&old_gdt);
  __ia16_sidt(&old_idt);
  ia16_descriptor_table_t new_gdt = {sizeof(gdt) - 1, data + (word)gdt};
  ia16_descriptor_table_t new_idt = {sizeof(idt) - 1, data + (word)idt};
  word interrupt_offset = (word)observe_stack;
  unsigned char *gate = idt + 0x30 * 8;
  gate[0] = interrupt_offset;
  gate[1] = interrupt_offset >> 8;
  gate[2] = MonitorCode;
  gate[3] = gate[4] = 0;
  gate[5] = 0x86;
  gate[6] = gate[7] = 0;
  __ia16_lgdt(&new_gdt);
  __ia16_lidt(&new_idt);
  ia16_mode_segments_t pm = {MonitorCode, MonitorData, MonitorData, CallerStack};
  __ia16_enter_protected_mode(pm);

  check_stack(TargetStack16, 0xa5c30000UL | StackTop);
  __builtin_ia16_sti();
  check_stack(TargetStack32, StackTop);
  __builtin_ia16_cli();
  check_stack(HighTargetStack, 0x10000UL | StackTop);
  if (target_visits != 3 || interrupt_visits != 3 ||
      stack16[0] != 0x4567 || stack32[0] != 0x4567 || stack_high[0] != 0x4567 ||
      stack16[511] != 0xcdef || stack32[511] != 0xcdef || stack_high[511] != 0xcdef ||
      stack16[256] != args[0] || stack16[257] != args[1] ||
      stack32[256] != args[0] || stack32[257] != args[1])
    fail();

  __ia16_leave_protected_mode(real);
  __ia16_lgdt(&old_gdt);
  __ia16_lidt(&old_idt);
  __builtin_ia16_outb(0xa1, slave);
  __builtin_ia16_outb(0x21, master);
  __builtin_ia16_outb(0x70, 0);
  __ia16_write_flags(old_flags);
  emit("PM_FARCALL_PASS\n");
  __ia16_intcall_ax(0x21, 0x4c00);
  fail();
}
