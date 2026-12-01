// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

_Static_assert(sizeof(ia16_far_entry32_state_t) == 52,
               "foreign far-entry snapshot must be 52 bytes");
_Static_assert(__builtin_offsetof(ia16_far_entry32_state_t, eax) == 0 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, ebp) == 24 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, esp) == 28 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, ds) == 32 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, ip) == 44 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, return_ip) == 46 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, return_cs) == 48 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, flags) == 50,
               "foreign far-entry snapshot offsets changed");

typedef void (__far *foreign_far_function_t)(void);

extern unsigned char foreign_entry_offset[];
extern unsigned char foreign_entry_stack_top[] __attribute__((aligned(2)));

static volatile foreign_far_function_t foreign_target;
static volatile unsigned char release_gate;
static volatile unsigned visits;
unsigned char foreign_entry_stack[2048] __attribute__((aligned(16)));

static struct {
  unsigned char before[8];
  unsigned char entries[32];
  unsigned char after[8];
} gdt_storage __attribute__((aligned(8)));

static ia16_descriptor_table_t old_gdt;
static ia16_descriptor_table_t old_idt;
static ia16_descriptor_table_t active_gdt;
static ia16_mode_segments_t original_segments;
static unsigned short original_flags;
static unsigned char original_master_pic_mask;
static unsigned char original_slave_pic_mask;
static unsigned char original_nmi_mask;

static ia16_far_entry32_state_t failed_state[2];
static ia16_far_entry32_state_t success_state;

static __attribute__((noreturn)) void fail(unsigned char code) {
  __builtin_ia16_outb(0xf4, code);
  for (;;)
    __builtin_ia16_hlt();
}

static void debug_byte(unsigned char value) {
  __builtin_ia16_outb(0xe9, value);
}

static void debug_string(const char *string) {
  while (*string)
    debug_byte((unsigned char)*string++);
}

static void debug_hex(unsigned long value, unsigned digits) {
  unsigned short upper = (unsigned short)(value >> 16);
  unsigned short lower = (unsigned short)value;
  while (digits) {
    unsigned shift = --digits * 4;
    unsigned short word = shift >= 16 ? upper : lower;
    unsigned short word_shift =
        (unsigned short)(shift >= 16 ? shift - 16 : shift);
    unsigned digit = (word >> word_shift) & 15;
    debug_byte((unsigned char)(digit < 10 ? '0' + digit : 'a' + digit - 10));
  }
}

static void set_descriptor(unsigned index, unsigned long base,
                           unsigned long limit, unsigned access,
                           unsigned flags) {
  unsigned char *descriptor = &gdt_storage.entries[index * 8];
  descriptor[0] = (unsigned char)limit;
  descriptor[1] = (unsigned char)(limit >> 8);
  descriptor[2] = (unsigned char)base;
  descriptor[3] = (unsigned char)(base >> 8);
  descriptor[4] = (unsigned char)(base >> 16);
  descriptor[5] = (unsigned char)access;
  descriptor[6] = (unsigned char)(flags | ((limit >> 16) & 15));
  descriptor[7] = (unsigned char)(base >> 24);
}

static void save_state(ia16_far_entry32_state_t *destination,
                       ia16_far_entry32_state_ptr_t source) {
  destination->eax = source->eax;
  destination->ebx = source->ebx;
  destination->ecx = source->ecx;
  destination->edx = source->edx;
  destination->esi = source->esi;
  destination->edi = source->edi;
  destination->ebp = source->ebp;
  destination->esp = source->esp;
  destination->ds = source->ds;
  destination->es = source->es;
  destination->fs = source->fs;
  destination->gs = source->gs;
  destination->ss = source->ss;
  destination->cs = source->cs;
  destination->ip = source->ip;
  destination->return_ip = source->return_ip;
  destination->return_cs = source->return_cs;
  destination->flags = source->flags;
}

static int seeded_gprs_match(const ia16_far_entry32_state_t *state) {
  return (state->eax >> 16) == 0x1357 &&
         (state->ebx >> 16) == 0x2468 &&
         (state->ecx >> 16) == 0x369c &&
         (state->edx >> 16) == 0x48ad &&
         (state->esi >> 16) == 0x5abe &&
         (state->edi >> 16) == 0x6bcd &&
         (state->ebp >> 16) == 0x7ced &&
         (state->esp >> 16) == 0x829a;
}

static int failure_state_matches(const ia16_far_entry32_state_t *state,
                                 unsigned expected_ds,
                                 unsigned expected_es) {
  return seeded_gprs_match(state) && state->ds == expected_ds &&
         state->es == expected_es && state->fs == 0x4567 &&
         state->gs == 0x5678 && state->ss == original_segments.ss &&
         state->cs == original_segments.cs &&
         state->ip == (unsigned short)foreign_entry_offset &&
         state->return_ip != 0 && state->return_cs == original_segments.cs;
}

static int guards_match(void) {
  for (unsigned i = 0; i < sizeof(gdt_storage.before); ++i)
    if (gdt_storage.before[i] != 0x69 || gdt_storage.after[i] != 0x96)
      return 0;
  for (unsigned i = 0; i < 8; ++i)
    if (foreign_entry_stack[i] != 0x3c ||
        foreign_entry_stack[2040 + i] != 0xa5)
      return 0;
  return 1;
}

static int descriptor_matches(unsigned index, unsigned long base,
                              unsigned long limit, unsigned access,
                              unsigned flags) {
  unsigned char expected[8];
  unsigned char *actual = &gdt_storage.entries[index * 8];
  expected[0] = (unsigned char)limit;
  expected[1] = (unsigned char)(limit >> 8);
  expected[2] = (unsigned char)base;
  expected[3] = (unsigned char)(base >> 8);
  expected[4] = (unsigned char)(base >> 16);
  expected[5] = (unsigned char)access;
  expected[6] = (unsigned char)(flags | ((limit >> 16) & 15));
  expected[7] = (unsigned char)(base >> 24);
  for (unsigned i = 0; i < sizeof(expected); ++i)
    if (actual[i] != expected[i])
      return 0;
  return 1;
}

static int protected_gdt_matches(void) {
  ia16_descriptor_table_t current;
  __ia16_sgdt(&current);
  return current.base == active_gdt.base &&
         current.limit == active_gdt.limit &&
         descriptor_matches(1, (unsigned long)success_state.return_cs << 4,
                            0xffff, 0x9b, 0) &&
         descriptor_matches(2, (unsigned long)success_state.ds << 4, 0xffff,
                            0x93, 0x40) &&
         descriptor_matches(3, (unsigned long)success_state.cs << 4, 0xffff,
                            0x93, 0x40);
}

static __attribute__((noreturn)) void transfer_to_original_continuation(
    ia16_far_entry32_state_ptr_t state) {
  save_state(&success_state, state);
  if (!failure_state_matches(&success_state, original_segments.ds,
                             original_segments.es) ||
      state->ds != original_segments.ds ||
      state->es != original_segments.es || state->ss != original_segments.ss ||
      state->ds != state->ss || state->cs != state->return_cs ||
      (state->flags & 0x0200))
    fail(0x21);

  set_descriptor(1, (unsigned long)state->return_cs << 4, 0xffff, 0x9b, 0);
  set_descriptor(2, (unsigned long)state->ds << 4, 0xffff, 0x93, 0x40);
  set_descriptor(3, (unsigned long)state->cs << 4, 0xffff, 0x93, 0x40);

  active_gdt.limit = sizeof(gdt_storage.entries) - 1;
  active_gdt.base = ((unsigned long)state->ds << 4) +
                    (unsigned short)gdt_storage.entries;
  __ia16_lgdt(&active_gdt);

  ia16_mode_segments_t protected_segments = {8, 16, 24, 16};
  __ia16_enter_protected_mode(protected_segments);

  unsigned long return_esp = ((unsigned short)state->esp + 4) & 0xffff;
  __builtin_x86_context_transfer32(
      state->eax, state->ebx, state->ecx, state->edx, state->esi, state->edi,
      state->ebp, 16, 24, 0, 0, state->return_ip, 8,
      ((unsigned long)state->flags & ~1UL) | 2UL, return_esp, 16);
  __builtin_unreachable();
}

#ifdef TEST_TRANSPARENT_RETURN
[[clang::ia16_far_entry32_transparent(foreign_entry_stack_top)]]
#else
[[clang::ia16_far_entry32(foreign_entry_stack_top)]]
#endif
void foreign_entry(ia16_far_entry32_state_ptr_t state) {
  unsigned call_number = ++visits;
  if (call_number <= 2) {
    save_state(&failed_state[call_number - 1], state);
    return;
  }
  if (call_number != 3)
    fail(0x22);
  transfer_to_original_continuation(state);
}

static __attribute__((noinline)) void call_foreign(void) {
#ifdef TEST_TRANSPARENT_RETURN
  if (visits == 0)
#else
  if (visits < 2)
#endif
    __builtin_ia16_sti();
  else
    __builtin_ia16_cli();
  foreign_target();
}

static int failure_returns_match(void) {
  return visits == 3 && failure_state_matches(&failed_state[0], 0x2345, 0x3456) &&
         failure_state_matches(&failed_state[1], 0x2345, 0x3456) &&
         failed_state[0].return_ip == failed_state[1].return_ip &&
         failed_state[0].return_cs == failed_state[1].return_cs;
}

static __attribute__((noreturn)) void finish_success(void) {
  ia16_mode_segments_t protected_segments = __ia16_read_mode_segments();
  if ((__ia16_read_cr0() & 1) == 0 || protected_segments.cs != 8 ||
      protected_segments.ds != 16 || protected_segments.es != 24 ||
      protected_segments.ss != 16 || !failure_returns_match() ||
      success_state.return_ip != failed_state[0].return_ip ||
      success_state.return_cs != failed_state[0].return_cs ||
      !protected_gdt_matches() || !guards_match())
    fail(0x23);

  __ia16_leave_protected_mode(original_segments);
  __ia16_lgdt(&old_gdt);
  __ia16_lidt(&old_idt);
  __builtin_ia16_outb(0x21, original_master_pic_mask);
  __builtin_ia16_outb(0xa1, original_slave_pic_mask);
  __builtin_ia16_outb(0x70, original_nmi_mask);
  __ia16_write_flags(original_flags);
  if ((__ia16_read_flags() & 0x200) != (original_flags & 0x200))
    fail(0x24);
  __ia16_intcall_ax(0x21, 0x4c00);
  fail(0x25);
}

[[noreturn, gnu::section(".start")]] void _start(void) {
  union {
    unsigned long bits;
    foreign_far_function_t function;
  } target;
  unsigned short cs;
  unsigned short gate_offset;
  unsigned long gate_linear;

  original_segments = __ia16_read_mode_segments();
  original_flags = __ia16_read_flags();
  if (original_segments.cs != original_segments.ds ||
      original_segments.ds != original_segments.es ||
      original_segments.ds != original_segments.ss)
    fail(0x20);
  __builtin_ia16_cli();
  original_master_pic_mask = __builtin_ia16_inb(0x21);
  original_slave_pic_mask = __builtin_ia16_inb(0xa1);
  original_nmi_mask = __builtin_ia16_inb(0x70);
  __builtin_ia16_outb(0x21, 0xff);
  __builtin_ia16_outb(0xa1, 0xff);
  __builtin_ia16_outb(0x70, original_nmi_mask | 0x80);
  __ia16_sgdt(&old_gdt);
  __ia16_sidt(&old_idt);
  visits = 0;
  release_gate = 0;

  for (unsigned i = 0; i < sizeof(gdt_storage.before); ++i) {
    gdt_storage.before[i] = 0x69;
    gdt_storage.after[i] = 0x96;
  }
  for (unsigned i = 0; i < 8; ++i) {
    foreign_entry_stack[i] = 0x3c;
    foreign_entry_stack[2040 + i] = 0xa5;
  }

  cs = __builtin_ia16_read_cs();
  target.bits = ((unsigned long)cs << 16) |
                (unsigned short)foreign_entry_offset;
  foreign_target = target.function;

  gate_offset = (unsigned short)&release_gate;
  gate_linear = ((unsigned long)original_segments.ds << 4) + gate_offset;
  debug_string("FAR373_READY ");
  debug_hex(cs, 4);
  debug_byte(' ');
  debug_hex((unsigned short)foreign_entry_offset, 4);
  debug_byte(' ');
  debug_hex(gate_linear, 8);
  debug_byte('\n');
  while (!release_gate) {
  }

  call_foreign();
  if (!failure_state_matches(&failed_state[0], 0x2345, 0x3456) ||
      !(failed_state[0].flags & 0x0200) ||
      !guards_match())
    fail(0x26);
  call_foreign();
  if (!failure_state_matches(&failed_state[1], 0x2345, 0x3456) ||
#ifdef TEST_TRANSPARENT_RETURN
      (failed_state[1].flags & 0x0200) ||
#else
      !(failed_state[1].flags & 0x0200) ||
#endif
      !guards_match())
    fail(0x27);
  call_foreign();
  finish_success();
}
