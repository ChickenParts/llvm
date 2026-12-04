// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -DTEST_CASE=1 -c %s -o /dev/null -Xclang -verify
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -DTEST_CASE=2 -c %s -o /dev/null -Xclang -verify
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -DTEST_CASE=3 -c %s -o /dev/null -Xclang -verify
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -DTEST_CASE=4 -c %s -o /dev/null -Xclang -verify
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -DTEST_CASE=5 -c %s -o /dev/null -Xclang -verify
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -DTEST_CASE=6 -c %s -o /dev/null -Xclang -verify
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -DTEST_CASE=7 -c %s -o /dev/null -Xclang -verify
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -fsyntax-only %s

typedef unsigned char u8;
typedef u8 __seg_ss *ss_u8_ptr;

extern void take_generic(const u8 *);
extern void take_ss(ss_u8_ptr);
const u8 *saved_pointer;

#if TEST_CASE == 1
void pass_address_to_generic(void) {
  u8 local = 1;
  take_generic(&local); // expected-error {{address of an SS local cannot convert to a generic near pointer when SS and DS differ; use __seg_ss or a far pointer}}
}
#endif

#if TEST_CASE == 2
void pass_array_to_generic(void) {
  u8 local[4] = {0};
  take_generic(local); // expected-error {{address of an SS local cannot convert to a generic near pointer when SS and DS differ; use __seg_ss or a far pointer}}
}
#endif

#if TEST_CASE == 3
const u8 *return_local_address(void) {
  u8 local = 1;
  return &local; // expected-error {{address of an SS local cannot convert to a generic near pointer when SS and DS differ; use __seg_ss or a far pointer}}
}
#endif

#if TEST_CASE == 4
void store_address_to_global(void) {
  u8 local = 1;
  saved_pointer = &local; // expected-error {{address of an SS local cannot convert to a generic near pointer when SS and DS differ; use __seg_ss or a far pointer}}
}
#endif

#if TEST_CASE == 5
void store_address_in_generic_local(void) {
  u8 local = 1;
  const u8 *p = &local; // expected-error {{address of an SS local cannot convert to a generic near pointer when SS and DS differ; use __seg_ss or a far pointer}}
  (void)p;
}
#endif

#if TEST_CASE == 6
const u8 *drop_ss_qualifier(ss_u8_ptr p) {
  return (const u8 *)p; // expected-error {{SS-relative pointer cannot convert to a generic near pointer when SS and DS differ; use a far pointer}}
}
#endif

#if TEST_CASE == 7
unsigned short erase_ss_segment(void) {
  u8 local = 1;
  return (unsigned short)&local; // expected-error {{cannot convert an SS-relative pointer to an integer when SS and DS differ}}
}
#endif
