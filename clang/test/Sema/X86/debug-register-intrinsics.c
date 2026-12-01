// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 -std=gnu23 \
// RUN:   -ffreestanding -fsyntax-only -verify %s

unsigned int DynamicRegister;

unsigned int __readdr(unsigned int);
void __writedr(unsigned int, unsigned int);

unsigned int valid_read(void) { return __readdr(0); }
void valid_write(unsigned int Value) { __writedr(7, Value); }

unsigned int read_dr4(void) { return __readdr(4); } // expected-error {{debug-register index 4 is reserved; valid indices are 0, 1, 2, 3, 6, or 7}}
void write_dr5(unsigned int Value) { __writedr(5, Value); } // expected-error {{debug-register index 5 is reserved; valid indices are 0, 1, 2, 3, 6, or 7}}
unsigned int read_dr8(void) { return __readdr(8); } // expected-error {{argument value 8 is outside the valid range [0, 7]}}
unsigned int read_dynamic(void) {
  // expected-error@+1 {{argument to '__readdr' must be a constant integer}}
  return __readdr(DynamicRegister);
}
void write_dynamic(unsigned int Register, unsigned int Value) {
  // expected-error@+1 {{argument to '__writedr' must be a constant integer}}
  __writedr(Register, Value);
}
