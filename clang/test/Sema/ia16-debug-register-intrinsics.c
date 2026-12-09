// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 80286 -std=c23 -ffreestanding -fsyntax-only -verify %s

unsigned long too_old_read(void) {
  return __readdr(7); // expected-error {{80386 or later}}
}

void too_old_write(void) {
  __writedr(7, 0x400); // expected-error {{80386 or later}}
}

__attribute__((target("arch=i386")))
void on_386(unsigned index, unsigned long value) {
  static_assert(__builtin_types_compatible_p(__typeof__(__readdr(0)),
                                             unsigned long));
  __writedr(7, value);
  __writedr(index, value); // expected-error {{must be a constant integer}}
  __writedr(8, value); // expected-error {{outside the valid range}}
  __writedr(5, value); // expected-error {{debug-register index 5 is reserved}}
  (void)__readdr(4); // expected-error {{debug-register index 4 is reserved}}
}
