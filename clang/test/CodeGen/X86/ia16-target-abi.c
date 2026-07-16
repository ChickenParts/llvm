// RUN: %clang_cc1 -triple ia16-none-elf -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple ia16-none-elf -DREGISTER_NAMES -fsyntax-only -verify %s

#ifdef REGISTER_NAMES
register unsigned short stack_pointer asm("sp");
register unsigned short frame_pointer asm("bp");
// expected-no-diagnostics
#else
signed char signed_char_identity(signed char x) { return x; }
unsigned char unsigned_char_identity(unsigned char x) { return x; }
unsigned short register_constraint(unsigned short x) {
  __asm__("" : "+r"(x));
  return x;
}

// IA-16 does not extend i8 arguments or results to an i386-sized register.
// CHECK-LABEL: define{{.*}} i8 @signed_char_identity(i8 noundef %x)
// CHECK-LABEL: define{{.*}} i8 @unsigned_char_identity(i8 noundef %x)
// CHECK-LABEL: define{{.*}} i16 @register_constraint(i16 noundef %x)
#endif
