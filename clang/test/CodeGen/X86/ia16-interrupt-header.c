// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -Werror -O0 -c %s -o %t.o
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -Werror -O2 -c %s -o %t.opt.o
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=large -std=gnu23 -Werror -O2 -c %s -o %t.large.o
// RUN: %clang -target ia16-none-omf -march=8086 -std=gnu23 -Werror -Oz -c %s -o %t.omf
#include <ia16intrin.h>
static_assert(sizeof(ia16_interrupt_frame_t) == 6);
static_assert(sizeof(ia16_saved_registers_t) == 18);
static_assert(sizeof(ia16_interrupt_registers32_t) == 28);
static_assert(sizeof(ia16_interrupt_frame_ptr_t) == 2);
static_assert(sizeof(ia16_saved_registers_ptr_t) == 2);
static_assert(sizeof(ia16_regs_t) == 20);

[[gnu::interrupt, clang::ia16_loadds]]
void handler(ia16_interrupt_frame_ptr_t frame) {
  auto regs = ia16_interrupt_registers();
  static_assert(__builtin_types_compatible_p(typeof(regs), ia16_saved_registers_ptr_t));
  regs->ax = 0;
  frame->flags &= (unsigned short)~1u;
}
