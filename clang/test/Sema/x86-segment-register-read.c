// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 -std=c23 -ffreestanding -fsyntax-only %s
// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -std=c23 -ffreestanding -fsyntax-only -verify=x64 %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -std=c23 -ffreestanding -fsyntax-only -verify=ia16 %s
// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 -std=c23 -fsyntax-only -verify=hosted %s

#if defined(__i386__) && !defined(__ia16__)
#if !__STDC_HOSTED__
unsigned short read_ds(void) { return __builtin_x86_read_ds(); }
unsigned short read_es(void) { return __builtin_x86_read_es(); }
unsigned short read_ss(void) { return __builtin_x86_read_ss(); }
void store_es8(unsigned short s, unsigned o, unsigned char v) {
  __builtin_x86_store_es8(s, o, v);
}
void store_es16(unsigned short s, unsigned o, unsigned short v) {
  __builtin_x86_store_es16(s, o, v);
}
void store_es32(unsigned short s, unsigned o, unsigned v) {
  __builtin_x86_store_es32(s, o, v);
}
#else
void wrong_hosted(void) {
  (void)__builtin_x86_read_ds(); // hosted-error {{builtin is not supported on this target}}
  (void)__builtin_x86_read_es(); // hosted-error {{builtin is not supported on this target}}
  (void)__builtin_x86_read_ss(); // hosted-error {{builtin is not supported on this target}}
  __builtin_x86_store_es8(0, 0, 0); // hosted-error {{builtin is not supported on this target}}
  __builtin_x86_store_es16(0, 0, 0); // hosted-error {{builtin is not supported on this target}}
  __builtin_x86_store_es32(0, 0, 0); // hosted-error {{builtin is not supported on this target}}
}
#endif
#elif defined(__x86_64__)
void wrong_x86_64(void) {
  (void)__builtin_x86_read_ds(); // x64-error {{builtin is not supported on this target}}
  (void)__builtin_x86_read_es(); // x64-error {{builtin is not supported on this target}}
  (void)__builtin_x86_read_ss(); // x64-error {{builtin is not supported on this target}}
  __builtin_x86_store_es8(0, 0, 0); // x64-error {{builtin is not supported on this target}}
  __builtin_x86_store_es16(0, 0, 0); // x64-error {{builtin is not supported on this target}}
  __builtin_x86_store_es32(0, 0, 0); // x64-error {{builtin is not supported on this target}}
}
#else
void wrong_ia16(void) {
  (void)__builtin_x86_read_ds(); // ia16-error {{builtin is not supported on this target}}
  (void)__builtin_x86_read_es(); // ia16-error {{builtin is not supported on this target}}
  (void)__builtin_x86_read_ss(); // ia16-error {{builtin is not supported on this target}}
  __builtin_x86_store_es8(0, 0, 0); // ia16-error {{builtin is not supported on this target}}
  __builtin_x86_store_es16(0, 0, 0); // ia16-error {{builtin is not supported on this target}}
  __builtin_x86_store_es32(0, 0, 0); // ia16-error {{builtin is not supported on this target}}
}
#endif
