#include <ia16intrin.h>

extern unsigned char __ia16_boot_stack_end[] __attribute__((aligned(2)));

[[noreturn, gnu::section(".boot"),
  clang::ia16_raw_entry(__ia16_boot_stack_end, IA16_ENTRY_SEGMENT_ZERO,
                        IA16_ENTRY_SEGMENT_ZERO, IA16_ENTRY_CLEAR_DF, 0,
                        IA16_ENTRY_NO_CAPTURE)]]
void boot(void) {
  for (;;)
    __builtin_ia16_hlt();
}
