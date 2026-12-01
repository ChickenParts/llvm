// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

typedef unsigned short word;
typedef __ia16_u32 dword;
typedef void (__far *foreign_far_function_t)(void);

struct guarded_stack {
  unsigned char before[8];
  unsigned char storage[2048];
  unsigned char after[8];
} __attribute__((aligned(16)));

struct terminal_stack_area {
  unsigned char before[16];
  unsigned char scratch[42];
  unsigned char after[8];
} __attribute__((aligned(16)));

_Static_assert(__builtin_offsetof(struct terminal_stack_area, scratch) == 16,
               "terminal scratch must start at a paragraph boundary");
_Static_assert(sizeof(((struct terminal_stack_area *)0)->scratch) == 42,
               "terminal scratch must contain exactly 42 bytes");

struct guarded_stack foreign_stack;
struct guarded_stack monitor_stack;
struct terminal_stack_area terminal_stack;

extern unsigned char foreign_entry_offset[];
extern unsigned char foreign_entry_stack_top[] __attribute__((aligned(2)));
extern unsigned char monitor_stack_bottom[] __attribute__((aligned(2)));
extern unsigned char monitor_stack_top[] __attribute__((aligned(2)));
extern unsigned char terminal_landing_offset[];
extern unsigned char terminal_worker_offset[];

static volatile foreign_far_function_t foreign_target;
volatile unsigned char release_gate;
static ia16_mode_segments_t original_segments;
static ia16_descriptor_table_t original_gdt;
static ia16_descriptor_table_t original_idt;
static unsigned short original_flags;
static unsigned char original_master_pic_mask;
static unsigned char original_slave_pic_mask;
static unsigned char original_nmi_mask;

static const __ia16_u32 output_eax = 0x13572468UL;
static const __ia16_u32 output_ebx = 0x2468ace0UL;
static const __ia16_u32 output_ecx = 0x369cdef1UL;
static const __ia16_u32 output_edx = 0x48adbe02UL;
static const __ia16_u32 output_esi = 0x5abec013UL;
static const __ia16_u32 output_edi = 0x6bcd2345UL;
static const __ia16_u32 output_ebp = 0x7ced4567UL;

static __attribute__((noreturn)) void fail(word code) {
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

static void debug_hex(dword value, word digits) {
  word upper = (word)(value >> 16);
  word lower = (word)value;
  while (digits) {
    word shift = --digits * 4;
    word source = shift >= 16 ? upper : lower;
    word source_shift = shift >= 16 ? shift - 16 : shift;
    word digit = (source >> source_shift) & 15;
    debug_byte((unsigned char)(digit < 10 ? '0' + digit : 'a' + digit - 10));
  }
}

static int incoming_upper_halves_match(ia16_far_entry32_state_ptr_t state) {
  return (word)(state->eax >> 16) == 0x1111 &&
         (word)(state->ebx >> 16) == 0x2222 &&
         (word)(state->ecx >> 16) == 0x3333 &&
         (word)(state->edx >> 16) == 0x4444 &&
         (word)(state->esi >> 16) == 0x5555 &&
         (word)(state->edi >> 16) == 0x6666 &&
         (word)(state->ebp >> 16) == 0x7777 &&
         (word)(state->esp >> 16) == 0x829a;
}

static int guards_match(void) {
  for (word i = 0; i != sizeof(foreign_stack.before); ++i) {
    if (foreign_stack.before[i] != 0x3c ||
        foreign_stack.after[i] != 0xa5 || monitor_stack.before[i] != 0x69 ||
        monitor_stack.after[i] != 0x96 || terminal_stack.before[i] != 0x51 ||
        terminal_stack.before[8 + i] != 0x62)
      return 0;
  }
  for (word i = 0; i != sizeof(terminal_stack.after); ++i)
    if (terminal_stack.after[i] != 0xc3)
      return 0;
  return 1;
}

static __attribute__((noreturn)) void restore_dos_and_exit(void) {
  __builtin_ia16_cli();
  __ia16_lgdt(&original_gdt);
  __ia16_lidt(&original_idt);
  __builtin_ia16_outb(0x21, original_master_pic_mask);
  __builtin_ia16_outb(0xa1, original_slave_pic_mask);
  __builtin_ia16_outb(0x70, original_nmi_mask);
  __ia16_write_flags(original_flags);
  __ia16_intcall_ax(0x21, 0x4c00);
  fail(0x3f);
}

[[clang::ia16_far]] __attribute__((noreturn))
unsigned short __watcall terminal_worker(unsigned short context) {
  if (context != 0 || __builtin_ia16_read_ss() != original_segments.ds ||
      !guards_match())
    fail(0x31);
  debug_string("CTX378_LAND\n");
  restore_dos_and_exit();
}

static __ia16_stack_function_t *terminal_worker_pointer(word cs) {
  union {
    __ia16_stack_function_t *function;
    word words[2];
  } target;
  target.words[0] = (word)terminal_worker_offset;
  target.words[1] = cs;
  return target.function;
}

__attribute__((noinline, used, noreturn)) void terminal_landing(void) {
  (void)__ia16_call_on_stack(
      original_segments.ds,
      (word)(unsigned long)monitor_stack_bottom,
      (word)(unsigned long)monitor_stack_top,
      terminal_worker_pointer(original_segments.cs), 0);
  __builtin_unreachable();
}

[[clang::ia16_far_entry32(foreign_entry_stack_top)]]
void foreign_entry(ia16_far_entry32_state_ptr_t state) {
  if (!incoming_upper_halves_match(state))
    fail(0x32);

  word code_segment = original_segments.cs;
  word scratch_offset = (word)&terminal_stack.scratch[0];
  word scratch_segment = code_segment + (scratch_offset >> 4);
  ia16_realmode_context_transfer32((ia16_realmode_context32_t){
      .regs = {output_eax,
               output_ebx,
               output_ecx,
               output_edx,
               output_esi,
               output_edi,
               output_ebp,
               original_segments.ds,
               (word)(code_segment + 0x0333),
               (word)(code_segment + 0x0111),
               (word)(code_segment + 0x0222),
               0xf2d5},
      .ip = (word)terminal_landing_offset,
      .cs = code_segment,
      .sp = 42,
      .ss = scratch_segment});
}

static void call_foreign(void) {
  foreign_target();
}

[[noreturn, gnu::section(".start")]] void _start(void) {
  union {
    dword bits;
    foreign_far_function_t function;
  } target;
  word cs;
  word gate_offset;

  original_segments = __ia16_read_mode_segments();
  original_flags = __ia16_read_flags();
  if (original_segments.cs != original_segments.ds ||
      original_segments.ds != original_segments.es ||
      original_segments.es != original_segments.ss)
    fail(0x20);
  __builtin_ia16_cli();
  original_master_pic_mask = __builtin_ia16_inb(0x21);
  original_slave_pic_mask = __builtin_ia16_inb(0xa1);
  original_nmi_mask = __builtin_ia16_inb(0x70);
  __builtin_ia16_outb(0x21, 0xff);
  __builtin_ia16_outb(0xa1, 0xff);
  __builtin_ia16_outb(0x70, original_nmi_mask | 0x80);
  __ia16_sgdt(&original_gdt);
  __ia16_sidt(&original_idt);

  for (word i = 0; i != 8; ++i) {
    foreign_stack.before[i] = 0x3c;
    foreign_stack.after[i] = 0xa5;
    monitor_stack.before[i] = 0x69;
    monitor_stack.after[i] = 0x96;
    terminal_stack.before[i] = 0x51;
    terminal_stack.before[8 + i] = 0x62;
    terminal_stack.after[i] = 0xc3;
  }
  for (word i = 0; i != sizeof(terminal_stack.scratch); ++i)
    terminal_stack.scratch[i] = (unsigned char)(0x80 + i);

  cs = __builtin_ia16_read_cs();
  target.bits = ((dword)cs << 16) | (word)foreign_entry_offset;
  foreign_target = target.function;
  release_gate = 0;
  gate_offset = (word)&release_gate;

  debug_string("CTX378_READY ");
  debug_hex(cs, 4);
  debug_byte(' ');
  debug_hex((word)foreign_entry_offset, 4);
  debug_byte(' ');
  debug_hex(((dword)cs << 4) + gate_offset, 8);
  debug_byte(' ');
  debug_hex((word)terminal_landing_offset, 4);
  debug_byte(' ');
  debug_hex((word)&terminal_stack.scratch[0], 4);
  debug_byte(' ');
  debug_hex(cs + ((word)&terminal_stack.scratch[0] >> 4), 4);
  debug_byte('\n');
  while (!release_gate) {
  }

  call_foreign();
  fail(0x33);
}
