// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=tiny -std=c23 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=medium -std=c23 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=compact -std=c23 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=large -std=c23 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -std=c23 -fsyntax-only -verify %s

typedef struct { unsigned short ip, cs, flags; } frame_t;
typedef frame_t __attribute__((address_space(2))) *frame_ptr_t;
extern unsigned short bottom[], top[], scratch[6], alternate[];
extern unsigned char unaligned[], short_scratch[10];
extern const unsigned short readonly[6];
unsigned short defined[6];
#define PRIVATE(B,T,S) [[clang::ia16_private_stack(B,T,S)]]
#define IRQ [[gnu::interrupt]]
PRIVATE(bottom,top,scratch) IRQ void valid(frame_ptr_t);
IRQ PRIVATE(bottom,top,scratch) void reversed(frame_ptr_t);
void valid(frame_ptr_t f) { f->flags |= 1; }
PRIVATE(bottom,top,scratch) IRQ void same(frame_ptr_t);
PRIVATE(bottom,top,scratch) IRQ void same(frame_ptr_t);
PRIVATE(bottom,alternate,scratch) IRQ void same(frame_ptr_t); // expected-error {{different linker operands}}
PRIVATE(bottom,top,scratch) void ordinary(void); // expected-error {{requires an interrupt handler or saved-register far callback}}
PRIVATE(bottom,top,scratch) IRQ [[noreturn]] void no_return(frame_ptr_t); // expected-error {{requires an interrupt handler or saved-register far callback}}
PRIVATE(bottom,top,scratch) IRQ __attribute__((returns_twice)) void twice(frame_ptr_t); // expected-error {{requires an interrupt handler or saved-register far callback}}
PRIVATE(bottom,top,short_scratch) IRQ void too_short(frame_ptr_t); // expected-error {{at least 12 bytes}}
PRIVATE(bottom,top,readonly) IRQ void read_only(frame_ptr_t); // expected-error {{at least 12 bytes}}
PRIVATE(bottom,top,defined) IRQ void definition(frame_ptr_t); // expected-error {{external linker declaration}}
PRIVATE(bottom,bottom,scratch) IRQ void alias(frame_ptr_t); // expected-error {{distinct linker declarations}}
PRIVATE(unaligned,top,scratch) IRQ void alignment(frame_ptr_t); // expected-error {{two-byte aligned}}
PRIVATE((unsigned short *)bottom,top,scratch) IRQ void cast_operand(frame_ptr_t); // expected-error {{external linker declaration}}
PRIVATE(bottom,top,scratch) IRQ __attribute__((target("arch=80186"))) void later_cpu(frame_ptr_t); // expected-error {{requires an 8086 target}}
[[clang::ia16_far, clang::ia16_saveregs, clang::ia16_loadds]]
PRIVATE(bottom,top,scratch) void callback(void) { __builtin_ia16_interrupt_registers(); }
PRIVATE(bottom,top,scratch) IRQ void can_enable(frame_ptr_t f) {
  __builtin_ia16_sti();
}
