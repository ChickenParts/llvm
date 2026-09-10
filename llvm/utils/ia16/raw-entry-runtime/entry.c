#include <ia16intrin.h>

extern unsigned char __raw_stack_end[] __attribute__((aligned(2)));
extern unsigned char __raw_snapshot_scratch[28]
    __attribute__((aligned(2)));

#if LINKER_SEGMENTS
extern unsigned char __raw_stack_segment;
extern unsigned char __raw_data_segment;
#define RAW_ENTRY_STACK_SEGMENT __raw_stack_segment
#define RAW_ENTRY_DATA_SEGMENT __raw_data_segment
#else
#define RAW_ENTRY_STACK_SEGMENT IA16_ENTRY_SEGMENT_CS
#define RAW_ENTRY_DATA_SEGMENT IA16_ENTRY_SEGMENT_CS
#endif

volatile ia16_entry_snapshot_t observed;

[[gnu::noinline, noreturn]] void observed_ready(void) {
  for (;;) {
  }
}

[[noreturn]]
[[clang::ia16_raw_entry(__raw_stack_end, RAW_ENTRY_STACK_SEGMENT,
                       RAW_ENTRY_DATA_SEGMENT, IA16_ENTRY_CLEAR_DF,
                       ENABLE_IF, IA16_ENTRY_CAPTURE_INCOMING,
                       __raw_snapshot_scratch)]]
void raw_entry(ia16_entry_snapshot_t incoming) {
  observed = incoming;
#if NEGATIVE
  --observed.sp;
#endif
  observed_ready();
}
