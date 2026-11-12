// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=small -O2 -S -o /dev/null -Xclang -verify %s

typedef unsigned short __attribute__((address_space(3))) far_word;
typedef unsigned short __attribute__((address_space(2))) stack_word;
typedef unsigned short __attribute__((address_space(7))) cs_word;

void conflicting_clobber(far_word *p) {
  __asm__ volatile("movw %%cs, %0" : "=m"(*p) : : "es"); // expected-error {{inline asm register constraint conflicts with a memory segment register}}
}

void different_segments(far_word *p, far_word *q) {
  __asm__ volatile("movw %1, %%ax; movw %%ax, %0" : "=m"(*p) : "m"(*q) : "ax"); // expected-error {{cannot guarantee a shared segment for far inline asm memory operands}}
}

void far_address(far_word *p) {
  __asm__ volatile("" : : "p"(p)); // expected-error {{far pointer cannot be represented by the inline asm address constraint 'p'}}
}

void conflicting_stack(stack_word *p) {
  __asm__ volatile("incw %0" : "+m"(*p) : : "ss"); // expected-error {{inline asm register constraint conflicts with a memory segment register}}
}

void conflicting_code(cs_word *p) {
  unsigned short x;
  __asm__ volatile("movw %1,%0" : "=r"(x) : "m"(*p) : "cs"); // expected-error {{inline asm register constraint conflicts with a memory segment register}}
}

void no_address_register(far_word *p) {
  __asm__ volatile("incw %0" : "+m"(*p) : : "bx", "si", "di"); // expected-error {{inline assembly requires more registers than available}}
}
