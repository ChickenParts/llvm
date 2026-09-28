// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 \
// RUN:   -ffreestanding -O0 -c %s -o %t-o0.o
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 \
// RUN:   -ffreestanding -Oz -c %s -o %t-oz.o

#include <ia16intrin.h>

extern unsigned char __stack_end[] __attribute__((aligned(2)));
extern unsigned char __scratch[28] __attribute__((aligned(2)));

// This is the original issue #65 reproduction: the snapshot's SS value is
// copied into an interrupt-register record before the DOS interrupt call.
[[noreturn]]
[[clang::ia16_raw_entry(__stack_end, IA16_ENTRY_SEGMENT_CS,
                        IA16_ENTRY_SEGMENT_CS, 1, 1, 1, __scratch)]]
void issue65(ia16_entry_snapshot_t incoming) {
  __ia16_regs r = {.ax = 0x0900, .ds = incoming.ss};
  __ia16_intcall(0x21, &r);
  for (;;) {
  }
}

// A small local allocation is enough to exercise the same post-entry frame
// adjustment, without depending on __ia16_intcall's staging record.
[[noreturn]]
[[clang::ia16_raw_entry(__stack_end, IA16_ENTRY_SEGMENT_CS,
                        IA16_ENTRY_SEGMENT_CS, 1, 1, 1, __scratch)]]
void raw_entry_local_array(ia16_entry_snapshot_t incoming) {
  volatile unsigned short local[10];
  local[0] = incoming.ss;
  local[9] = 0;
  for (;;) {
  }
}
