// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -std=gnu23 -fsyntax-only -verify %s

typedef struct { unsigned short ip, cs, flags; } frame_t;
typedef frame_t __attribute__((address_space(2))) *frame_ptr_t;
typedef struct { unsigned short es, ds, ax, cx, dx, bx, si, di, bp; } regs_t;
typedef regs_t __attribute__((address_space(2))) *regs_ptr_t;
typedef struct {
  unsigned short es, ds;
  unsigned long eax, ecx, edx, ebx;
  unsigned short si, di, bp, flags;
} regs32_t;
typedef regs32_t __attribute__((address_space(2))) *regs32_ptr_t;

[[clang::ia16_interrupt_service32]]
__attribute__((target("arch=i386,no-x87")))
void e820_service(regs_ptr_t regs, frame_ptr_t frame, regs32_ptr_t state) {
  state->eax = 0x11223344UL;
}

typedef __typeof__(e820_service) *service_ptr_t;

void ordinary_caller(regs_ptr_t regs, frame_ptr_t frame, regs32_ptr_t state) {
  e820_service(regs, frame, state); // expected-error {{IA16 interrupt service helper may only be called directly from an IA16 interrupt handler}}
}

[[gnu::interrupt]] void interrupt_caller(frame_ptr_t frame) {
  regs_ptr_t regs = (regs_ptr_t)__builtin_ia16_interrupt_registers();
  regs32_t state;
  e820_service(regs, frame, (regs32_ptr_t)&state);
}

[[gnu::interrupt]] void indirect_caller(frame_ptr_t frame) {
  regs_ptr_t regs = (regs_ptr_t)__builtin_ia16_interrupt_registers();
  regs32_t state;
  service_ptr_t call = e820_service;
  call(regs, frame, (regs32_ptr_t)&state); // expected-error {{IA16 interrupt service helper may only be called directly from an IA16 interrupt handler}}
}

[[clang::ia16_interrupt_service32]]
__attribute__((target("arch=i386,no-x87")))
unsigned short bad_return(regs_ptr_t regs, frame_ptr_t frame, // expected-error {{IA16 interrupt service helper must return void}}
                          regs32_ptr_t state);

[[clang::ia16_interrupt_service32]]
__attribute__((target("arch=8086,no-x87")))
void missing_386_target(regs_ptr_t regs, frame_ptr_t frame, // expected-error {{IA16 interrupt service helper requires a function target of 80386 or later}}
                        regs32_ptr_t state);

[[clang::ia16_interrupt_service32]]
__attribute__((target("arch=i386")))
void missing_no_x87(regs_ptr_t regs, frame_ptr_t frame, // expected-error {{IA16 interrupt service helper requires an explicit no-x87 target feature}}
                    regs32_ptr_t state);

[[clang::ia16_interrupt_service32]]
__attribute__((target("arch=i386,no-x87")))
void bad_signature(regs_ptr_t regs, frame_ptr_t frame); // expected-error {{IA16 interrupt service helper requires a full-width-state pointer, saved-register pointer, and interrupt-frame pointer}}

[[clang::ia16_interrupt_service32]]
__attribute__((target("arch=i386,no-x87"), naked))
void naked_service(regs_ptr_t regs, frame_ptr_t frame, // expected-error {{IA16 interrupt service helper does not support naked, dynamic-stack, returns-twice, variadic, or inlined functions}}
                   regs32_ptr_t state);

void bad_chain(regs32_ptr_t state) {
  __builtin_ia16_intrchain32(0xf0001234UL, state); // expected-error {{full-width IA16 vector chaining requires an IA16 interrupt service helper}}
}

__attribute__((target("arch=i386,no-x87"))) [[gnu::interrupt]]
void i386_dispatch(frame_ptr_t frame) {
  regs_ptr_t regs = (regs_ptr_t)__builtin_ia16_interrupt_registers();
  regs32_t state;
  e820_service(regs, frame, (regs32_ptr_t)&state); // expected-error {{IA16 interrupt service helper must be dispatched by an 8086-targeted interrupt handler}}
}
