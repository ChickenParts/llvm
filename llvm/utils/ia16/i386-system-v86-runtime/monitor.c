// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <x86contextintrin.h>
#include <x86interruptintrin.h>
#include <x86systemintrin.h>

#ifndef SHARED_V86
#define SHARED_V86 0
#endif
#ifndef MONITOR_FAULT
#define MONITOR_FAULT 0
#endif

typedef unsigned char u8;
typedef unsigned short u16;
typedef unsigned int u32;

// Freestanding support for implicit aggregate initialization.
void *memset(void *destination, int byte, __SIZE_TYPE__ count) {
  volatile u8 *out = destination;
  while (count--)
    *out++ = byte;
  return destination;
}

enum {
  Code = 8, Data = 16, Task = 24,
  PageFault = 14, GeneralProtection = 13, Timer = 32,
  Alias = 0x300000, Missing = Alias + 4096,
  VM = 1 << 17, IF = 1 << 9, PG = 1u << 31,
  V86CS = 0x1000, V86SS = 0x5000, V86SP = 0x1000,
};

typedef struct { u32 low, high; } descriptor;
static descriptor gdt[4], idt[0x21];
static u32 tss[26];
u32 ring0_stack[1024] __attribute__((aligned(16)));
extern unsigned char v86_stack_top[];
static u32 table_stack[512] __attribute__((aligned(16)));
static u32 directory[1024] __attribute__((aligned(4096)));
static u32 translations[1024] __attribute__((aligned(4096)));
static volatile u32 page_a[1024] __attribute__((aligned(4096)));
static volatile u32 page_b[1024] __attribute__((aligned(4096)));
static volatile u32 page_faults, cli_faults, out_faults, timer_irqs;
static volatile u32 v86_page_faults;
extern const u8 v86_entry[], v86_cli[], v86_out[], v86_done[];
extern volatile u8 v86_irq_seen;

[[noreturn]] static void finish(unsigned error) {
  const char *message = error ? "I386_SYSTEM_V86_FAIL\n" : "I386_SYSTEM_V86_PASS\n";
  for (; *message; ++message)
    x86_outb(0xe9, *message);
  if (error)
    x86_outb(0xe9, 'A' + error);
  x86_outb(0xf4, error);
  for (;;)
    ;
}

static inline __attribute__((always_inline, no_caller_saved_registers))
void refresh(const void *address) {
#if USE_INVLPG
  x86_invlpg(address);
#else
  (void)address;
  x86_write_cr3(x86_read_cr3());
#endif
}

[[gnu::interrupt]]
void page_fault(x86_interrupt32_frame_t *frame, unsigned int error) {
  (void)frame;
  u32 fault_address = __builtin_x86_read_cr2();
  if (error != 0 || fault_address != Missing || page_faults != 0) {
    __builtin_x86_outb(0xe9, 'P');
    __builtin_x86_outb(0xf4, 0x15);
    for (;;)
      ;
  }
  ++page_faults;
  translations[Missing >> 12] = (u32)page_b | 3;
  refresh((void *)Missing);
}

static unsigned ip(const u8 *address) { return (unsigned)address & 0xffff; }

static void check_v86(const x86_owned_interrupt32_state_t *s) {
  if ((s->eflags & (VM | IF | 0x3000)) != (VM | IF) ||
      s->cs != V86CS || s->ss != V86SS || (u16)s->esp != V86SP ||
      s->ds != 0x1110 || s->es != 0x2200 ||
      s->fs != 0x3300 || s->gs != 0x4400 ||
      s->esi != 0x98761234)
    finish(10);
}

static void handle_irq(x86_owned_v86_interrupt32_state_t *s) {
  check_v86(s);
  ++timer_irqs;
  s->ebx = 0xf00dbeef;
  v86_irq_seen = 1;
#if SHARED_V86
  x86_outb(0x3e9, 0);
#endif
  x86_outb(0x21, 0xff);
  x86_outb(0x20, 0x20);
}

static void handle_gp(x86_owned_v86_exception32_state_t *s, unsigned error) {
  check_v86(s);
  if (error != 0)
    finish(11);
  unsigned char opcode = *(const unsigned char *)((V86CS << 4) + s->eip);
  if (s->eip == ip(v86_cli) && opcode == 0xfa && cli_faults == 0) {
    ++cli_faults;
    s->eax = 0x1234abcd;
    // A V86 EIP edit must be limited to the real-mode offset.
    s->eip = 0x12340000 | (s->eip + 1);
  } else if (s->eip == ip(v86_out) && opcode == 0xe6 && cli_faults == 1 &&
             out_faults == 0) {
    if (*(const unsigned char *)((V86CS << 4) + s->eip + 1) != 0xe9)
      finish(12);
    ++out_faults;
    s->eip += 2;
  } else if (s->eip == ip(v86_done) && opcode == 0xcd) {
    if (cli_faults != 1 || out_faults != 1 || timer_irqs != 1 ||
        v86_page_faults != SHARED_V86)
      finish(13);
    finish(0);
  } else {
    finish(14);
  }
}

#if SHARED_V86
[[noreturn]] static void report_monitor_fault(unsigned esp, unsigned vm) {
  const volatile u32 *frame = (const volatile u32 *)esp;
  if (!MONITOR_FAULT || vm != X86_OWNED_V86_OTHER_VM_UNKNOWN ||
      esp < (u32)table_stack || esp + 16 > (u32)(table_stack + 512) ||
      frame[2] != Code || (frame[3] & VM) ||
      x86_read_ds() != Data || x86_read_es() != Data || x86_read_ss() != Data ||
      (__builtin_ia32_readeflags_u32() & (IF | (1 << 10))))
    finish(17);
  if (MONITOR_FAULT == 1) {
    if (frame[0] != 0 || x86_read_cr2() != Missing || page_faults != 1)
      finish(18);
  } else if (frame[0] != 0xfff8) {
    finish(19);
  }
  finish(0);
}

[[clang::x86_owned_v86_shared32(Data, Data, &v86_stack_top,
                              report_monitor_fault)]]
void shared_gp(x86_owned_v86_shared32_state_t *s, unsigned has_error,
               unsigned error) {
  if (has_error)
    handle_gp(s, error);
  else if (error == 0)
    handle_irq(s);
  else
    finish(15);
}

[[clang::x86_owned_v86_shared32(Data, Data, &v86_stack_top,
                              report_monitor_fault)]]
void shared_pf(x86_owned_v86_shared32_state_t *s, unsigned has_error,
               unsigned error) {
  check_v86(s);
  if (has_error != 1 || error != 4 || x86_read_cr2() != 0x34000 ||
      v86_page_faults++)
    finish(16);
  translations[0x34000 >> 12] = (u32)page_b | 7;
  refresh((void *)0x34000);
}
#else
[[clang::x86_owned_v86_interrupt32(Data, Data)]]
void timer(x86_owned_v86_interrupt32_state_t *s) { handle_irq(s); }
[[clang::x86_owned_v86_exception32(Data, Data)]]
void v86_gp(x86_owned_v86_exception32_state_t *s, unsigned error) {
  handle_gp(s, error);
}
#endif

static void set_gate(unsigned vector, u32 address) {
  idt[vector].low = (Code << 16) | (address & 0xffff);
  idt[vector].high = (address & 0xffff0000) | 0x8e00;
}

[[noreturn]] static void after_tables(void) {
  x86_descriptor_table_t gdtr, idtr;
  x86_sgdt(&gdtr);
  x86_sidt(&idtr);
  if (gdtr.base != (u32)gdt || gdtr.limit != sizeof(gdt) - 1 ||
      idtr.base != (u32)idt || idtr.limit != sizeof(idt) - 1 ||
      x86_read_ds() != Data || x86_read_es() != Data || x86_read_ss() != Data)
    finish(2);

  u16 msw = x86_smsw();
  x86_lmsw(msw);
  unsigned long cr0 = x86_read_cr0();
  if (!(msw & 1) || x86_smsw() != (u16)cr0)
    finish(3);

#if USE_CR4
  unsigned long cr4 = x86_read_cr4();
  x86_write_cr4(cr4);
  if (x86_read_cr4() != cr4)
    finish(9);
#endif
  unsigned old_dr0 = x86_read_dr(0);
  x86_write_dr(0, (u32)page_a);
  if (x86_read_dr(0) != (u32)page_a)
    finish(8);
  x86_write_dr(0, old_dr0);

  for (unsigned i = 0; i < 1024; ++i) {
    directory[i] = 0;
    translations[i] = (i << 12) | 3;
  }
  translations[(u32)v86_entry >> 12] |= 4;
  translations[(u32)&v86_irq_seen >> 12] |= 4;
  translations[((V86SS << 4) + V86SP - 4) >> 12] |= 4;
  directory[0] = (u32)translations | 7;
  translations[Alias >> 12] = (u32)page_a | 3;
  translations[Missing >> 12] = 0;
  page_a[0] = 0x11223344;
  page_b[0] = 0xaabbccdd;
  x86_write_cr3((u32)directory);
  if (x86_read_cr3() != (u32)directory)
    finish(4);
  x86_write_cr0(cr0 | PG);
  volatile u32 *alias = (void *)Alias;
  if (*alias != 0x11223344)
    finish(5);
  translations[Alias >> 12] = (u32)page_b | 3;
  refresh((void *)Alias);
  if (*alias != 0xaabbccdd)
    finish(6);
  if (*(volatile u32 *)Missing != 0xaabbccdd || page_faults != 1 ||
      x86_read_cr2() != Missing)
    finish(7);

#if !V86_WITH_PAGING
  x86_write_cr0(cr0);
#endif
#if SHARED_V86
  translations[0x34000 >> 12] = 0;
  refresh((void *)0x34000);
  set_gate(GeneralProtection, (u32)shared_gp);
  set_gate(PageFault, (u32)shared_pf);
#if MONITOR_FAULT == 1
  translations[Missing >> 12] = 0;
  refresh((void *)Missing);
  (void)*(volatile u32 *)Missing;
  finish(20);
#elif MONITOR_FAULT == 2
  x86_store_es8(0xfff8, 0, 0);
  finish(21);
#endif
#endif
  // Initialize the PIC and unmask only IRQ0.
  x86_outb(0x20, 0x11); x86_outb(0xa0, 0x11);
  x86_outb(0x21, SHARED_V86 ? 8 : Timer); x86_outb(0xa1, 0x28);
  x86_outb(0x21, 4); x86_outb(0xa1, 2);
  x86_outb(0x21, 1); x86_outb(0xa1, 1);
  x86_outb(0xa1, 0xff); x86_outb(0x21, SHARED_V86 ? 0xdf : 0xfe);
#if SHARED_V86
  x86_outb(0x3eb, 3);
  x86_outb(0x3ec, 8);
  x86_outb(0x3e9, 2);
#else
  x86_outb(0x43, 0x34);
  x86_outb(0x40, 0); x86_outb(0x40, 0x10);
#endif

  const x86_v86_context_t client = {
      .eax = 0xaabbccdd, .esi = 0x98761234,
      .ds = 0x1110, .es = 0x2200, .fs = 0x3300, .gs = 0x4400,
      .eip = ip(v86_entry), .cs = V86CS,
      .eflags = IF, .esp = V86SP, .ss = V86SS,
  };
  x86_enter_v86(&client);
}

[[noreturn]] void monitor_start(void) {
  x86_descriptor_table_t old;
  x86_sgdt(&old);
  if (old.limit != 23)
    finish(1);
  gdt[0] = (descriptor){0, 0};
  gdt[1] = (descriptor){0xffff, 0x00cf9a00};
  gdt[2] = (descriptor){0xffff, 0x00cf9200};
  unsigned base = (u32)tss;
  gdt[3] = (descriptor){(base << 16) | 103,
                        (base & 0xff000000) | ((base >> 16) & 0xff) | 0x8900};
  for (unsigned i = 0; i < 26; ++i)
    tss[i] = 0;
  tss[1] = (u32)v86_stack_top;
  tss[2] = Data;
  tss[25] = 104 << 16;
  page_faults = cli_faults = out_faults = timer_irqs = v86_page_faults = 0;
  for (unsigned i = 0; i < 0x21; ++i)
    idt[i] = (descriptor){0, 0};
  set_gate(PageFault, (u32)page_fault);
#if !SHARED_V86
  set_gate(GeneralProtection, (u32)v86_gp);
  set_gate(Timer, (u32)timer);
#endif
  x86_lgdt(&(x86_descriptor_table_t){sizeof(gdt) - 1, (u32)gdt});
  x86_lidt(&(x86_descriptor_table_t){sizeof(idt) - 1, (u32)idt});
  x86_ltr(Task);
  x86_context_transfer32(((x86_context32_t){
      .ds = Data, .es = Data, .ss = Data, .cs = Code,
      .eip = (u32)after_tables, .esp = (u32)(table_stack + 512) - 4,
      .eflags = 2,
  }));
}
