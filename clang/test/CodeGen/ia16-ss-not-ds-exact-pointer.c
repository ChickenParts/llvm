// RUN: %clang -target ia16-pc-windows-elf -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -Wno-return-stack-address -DCASE=1 -c %s -o /dev/null -Xclang -verify
// RUN: %clang -target ia16-pc-windows-elf -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -Wno-return-stack-address -DCASE=2 -c %s -o /dev/null -Xclang -verify
// RUN: %clang -target ia16-pc-windows-elf -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -Wno-return-stack-address -DCASE=3 -c %s -o /dev/null -Xclang -verify
// RUN: %clang -target ia16-pc-windows-elf -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -Wno-return-stack-address -DCASE=4 -c %s -o /dev/null -Xclang -verify
// RUN: %clang -target ia16-pc-windows-elf -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -Wno-return-stack-address -DCASE=5 -c %s -o /dev/null -Xclang -verify
// RUN: %clang -target ia16-pc-windows-elf -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -Wno-return-stack-address -DCASE=6 -c %s -o /dev/null -Xclang -verify
// RUN: %clang -target ia16-pc-windows-elf -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -c %s -o /dev/null -Xclang -verify=valid
// RUN: %clang -target ia16-pc-windows-elf -march=8086 -mmemory-model=small -std=gnu23 -DCASE=1 -c %s -o /dev/null

struct record { char field; };
void take(char *);
void take_record(struct record *);
void take_ss(char __seg_ss *);
void take_far(char __far *);
char global;
char *saved;

#if CASE == 1
void pass_scalar(void) {
  char local;
  take(&local); // expected-error {{address of an SS local cannot convert to a generic near pointer}}
}
#elif CASE == 2
void initialize_pointer(void) {
  char local;
  char *p = &local; // expected-error {{address of an SS local cannot convert to a generic near pointer}}
  take(p);
}
#elif CASE == 3
char *return_field(void) {
  struct record local;
  return &local.field; // expected-error {{address of an SS local cannot convert to a generic near pointer}}
}
#elif CASE == 4
void pass_record(void) {
  struct record local;
  take_record(&local); // expected-error {{address of an SS local cannot convert to a generic near pointer}}
}
#elif CASE == 5
void assign_field(void) {
  struct record local;
  saved = &local.field; // expected-error {{address of an SS local cannot convert to a generic near pointer}}
}
#elif CASE == 6
void pass_conditional(int flag) {
  struct record local;
  take(flag ? &local.field : &global); // expected-error {{address of an SS local cannot convert to a generic near pointer}}
}
#else
// valid-no-diagnostics
void explicit_segments(void) {
  struct record local;
  *(&local.field) = 1;
  take_ss((char __seg_ss *)&local.field);
  take_far((char __far *)&local.field);
  take_far((char __far *)(local.field ? &local.field : &local.field));
  take(&global);
}
#endif
