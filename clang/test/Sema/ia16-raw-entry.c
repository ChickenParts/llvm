// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -std=c23 \
// RUN:   -fsyntax-only -verify %s
// expected-no-diagnostics

#include <ia16intrin.h>

extern unsigned char __stack_end[] __attribute__((aligned(2)));
extern unsigned char __stack_segment;
extern unsigned short __data_segment;
extern unsigned char __entry_snapshot_scratch[28] __attribute__((aligned(2)));

[[clang::ia16_raw_entry(__stack_end, IA16_ENTRY_SEGMENT_CS,
                        IA16_ENTRY_SEGMENT_CS, IA16_ENTRY_CLEAR_DF,
                        IA16_ENTRY_ENABLE_IF_AFTER_SETUP,
                        IA16_ENTRY_CAPTURE_INCOMING,
                        __entry_snapshot_scratch)]]
[[noreturn]] void com_entry(ia16_entry_snapshot_t incoming) {
  (void)incoming;
  for (;;) {
  }
}

[[clang::ia16_raw_entry(__stack_end, __stack_segment, __data_segment,
                        IA16_ENTRY_CLEAR_DF,
                        IA16_ENTRY_ENABLE_IF_AFTER_SETUP,
                        IA16_ENTRY_CAPTURE_INCOMING,
                        __entry_snapshot_scratch)]]
[[noreturn]] void linker_segments(ia16_entry_snapshot_t incoming) {
  (void)incoming;
  for (;;) {
  }
}

[[clang::ia16_raw_entry(__stack_end, IA16_ENTRY_SEGMENT_ZERO,
                        IA16_ENTRY_SEGMENT_ZERO, IA16_ENTRY_CLEAR_DF,
                        IA16_ENTRY_ENABLE_IF_AFTER_SETUP,
                        IA16_ENTRY_NO_CAPTURE)]]
[[noreturn]] void compact_entry(void) {
  for (;;) {
  }
}
