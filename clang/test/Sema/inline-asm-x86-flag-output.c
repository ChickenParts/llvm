// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -std=c23 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple i386-pc-linux-gnu -std=c23 -fsyntax-only -verify %s

void valid_flag_output(unsigned short x) {
  unsigned char carry;
  __asm__ volatile("cmpw $1, %1" : "=@ccc"(carry) : "r"(x) : "cc");
}

void invalid_flag_output(unsigned short x) {
  unsigned char carry;
  __asm__ volatile("cmpw $1, %1" : "=@cc"(carry) : "r"(x) : "cc");
  // expected-error@-1{{invalid output constraint '=@cc' in asm}}
}
