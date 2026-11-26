#include <ia16intrin.h>
extern unsigned char __ia16_boot_scratch[28] __attribute__((aligned(2)));
extern unsigned char __ia16_boot_stack_end[] __attribute__((aligned(2)));
[[noreturn, gnu::section(".text.boot"),
  clang::ia16_raw_entry(__ia16_boot_stack_end, IA16_ENTRY_SEGMENT_ZERO,
                        IA16_ENTRY_SEGMENT_ZERO, IA16_ENTRY_CLEAR_DF,
                        0,
                        IA16_ENTRY_CAPTURE_INCOMING, __ia16_boot_scratch)]]
void boot(ia16_entry_snapshot_t incoming) {
  __builtin_ia16_outb(0xe9, (unsigned char)incoming.dx);
  for (;;) __builtin_ia16_hlt();
}
