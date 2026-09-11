// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mrelocation-model static -mmemory-model=tiny -O0 -std=c23 -ffreestanding -emit-obj -mllvm -verify-machineinstrs -o %t.tiny.O0.o %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mrelocation-model static -mmemory-model=tiny -O2 -std=c23 -ffreestanding -emit-obj -mllvm -verify-machineinstrs -o %t.tiny.O2.o %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mrelocation-model static -mmemory-model=tiny -Oz -std=c23 -ffreestanding -emit-obj -mllvm -verify-machineinstrs -o %t.tiny.Oz.o %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mrelocation-model static -mmemory-model=small -O0 -std=c23 -ffreestanding -emit-obj -mllvm -verify-machineinstrs -o %t.small.O0.o %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mrelocation-model static -mmemory-model=small -O2 -std=c23 -ffreestanding -emit-obj -mllvm -verify-machineinstrs -o %t.small.O2.o %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mrelocation-model static -mmemory-model=small -Oz -std=c23 -ffreestanding -emit-obj -mllvm -verify-machineinstrs -o %t.small.Oz.o %s

// Fixed locals and a helper call require legal stack adjustment at every level.
typedef struct { unsigned short ip, cs, flags; } frame_t;
typedef frame_t __attribute__((address_space(2))) *ia16_interrupt_frame_ptr_t;
typedef struct { unsigned short es, ds, ax, cx, dx, bx, si, di, bp; } regs_t;
typedef regs_t __attribute__((address_space(2))) *ia16_saved_registers_ptr_t;
#define ia16_interrupt_registers() ((ia16_saved_registers_ptr_t)__builtin_ia16_interrupt_registers())
extern unsigned short bottom[],top[],scratch[6];
extern volatile unsigned short state;
extern void helper(unsigned short);
[[gnu::interrupt, clang::ia16_loadds, clang::ia16_private_stack(bottom,top,scratch)]]
void body_probe(ia16_interrupt_frame_ptr_t frame) {
  volatile unsigned short values[8];
  values[3] = frame->flags;
  helper(values[3]);
  ia16_saved_registers_ptr_t regs = ia16_interrupt_registers();
  regs->ax = state;
  regs->bx = values[3];
  frame->flags ^= 1;
}
