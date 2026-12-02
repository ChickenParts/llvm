// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <x86contextintrin.h>
#include <x86interruptintrin.h>

enum {
  CLIENT_STACK_SIZE = 1024,
  CLIENT_STACK_ALIAS_DELTA = 0x1000,
  SEL_CLIENT_CODE = 40,
  SEL_CLIENT_DATA = 48,
  SEL_CLIENT_SS = 56,
  RESUME_FLAG = 0x10000u
};

volatile unsigned long client_code_base;
volatile unsigned long client_data_base;

volatile unsigned char client_release;
volatile unsigned client_result;
volatile unsigned debug_target_hits;
volatile unsigned watched_value __attribute__((aligned(4)));
x86_intcall32_regs_t client_request;
volatile unsigned char client_stack[CLIENT_STACK_SIZE]
    __attribute__((section(".client_stack"), aligned(16)));

unsigned int __readdr(unsigned int);
void __writedr(unsigned int, unsigned int);

[[gnu::noinline]] void debug_target(void) { debug_target_hits++; }

#define SOFTWARE_INTERRUPT(vector) do {                                      \
  client_request.eax = 0x12340000u | (vector);                              \
  client_request.ebx = 0x23450001u;                                          \
  client_request.ecx = 0x34560002u;                                          \
  client_request.edx = 0x45670003u;                                          \
  client_request.esi = 0x56780004u;                                          \
  client_request.edi = 0x67890005u;                                          \
  client_request.ebp = 0x789a0006u;                                          \
  client_request.eflags = 2;                                                 \
  x86_intcall32((vector), &client_request);                                  \
  if (client_request.eax != (0x12340000u | (vector)) ||                      \
      client_request.ebx != 0x23450001u ||                                  \
      client_request.ecx != 0x34560002u ||                                  \
      client_request.edx != 0x45670003u ||                                  \
      client_request.esi != 0x56780004u ||                                  \
      client_request.edi != 0x67890005u ||                                  \
      client_request.ebp != 0x789a0006u)                                    \
    client_result = 0;                                                       \
} while (0)

[[noreturn, gnu::section(".client.entry")]] void client_entry(void) {
  client_result = 1;
  __writedr(7, 0);
  __writedr(6, 0xffff0ff0u);

  /* These two software interrupts directly expose the opt-in distinction in
   * their hardware return frames, independent of #DB emulator RF behavior. */
  SOFTWARE_INTERRUPT(0x31);
  SOFTWARE_INTERRUPT(0x32);
  SOFTWARE_INTERRUPT(0x33);

  debug_target_hits = 0;
  __writedr(0, (unsigned)(client_code_base + (unsigned long)debug_target));
  __writedr(6, 0xffff0ff0u);
  __writedr(7, 1u); /* local execute breakpoint at DR0 */
  debug_target();
  debug_target();
  unsigned execute_ok = debug_target_hits == 2 && __readdr(0) ==
                            (unsigned)(client_code_base +
                                       (unsigned long)debug_target) &&
                        (__readdr(7) & 0x000f0003u) == 1u;
  __writedr(7, 0);

  watched_value = 0;
  __writedr(0, (unsigned)(client_data_base +
                          (unsigned long)&watched_value));
  __writedr(6, 0xffff0ff0u);
  __writedr(7, 0x00010001u); /* local one-byte write breakpoint at DR0 */
  watched_value = 0x388c2026u;
  unsigned data_ok = watched_value == 0x388c2026u &&
                     (__readdr(7) & 0x000f0003u) == 0x00010001u;
  __writedr(7, 0);

  if (!execute_ok || !data_ok)
    client_result = 0;

  /* Terminate through the same owned provider stack after checking all
   * breakpoint and data-watch state. */
  client_request.eax = 0x0a214c01u;
  client_request.ebx = 0x0b220002u;
  client_request.ecx = 0x0c230003u;
  client_request.edx = 0x0d240004u;
  client_request.esi = 0x0e250005u;
  client_request.edi = 0x0f260006u;
  client_request.ebp = 0x10270007u;
  client_request.eflags = 2;
  x86_intcall32(0x21, &client_request);
  client_result = 0;
  __builtin_trap();
}
