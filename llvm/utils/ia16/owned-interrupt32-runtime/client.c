// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <x86contextintrin.h>
#include <x86interruptintrin.h>

enum {
  CLIENT_STACK_SIZE = 1024,
  CLIENT_STACK_ALIAS_DELTA = 0x1000,
  SEL_CLIENT_CODE = 40,
  SEL_CLIENT_DATA = 48,
  SEL_CLIENT_SS = 56,
  PROVIDER_ENTRIES = 5,
  PROVIDER_INT31_ENTRIES = 4
};

volatile unsigned char client_release;
volatile unsigned client_result;
x86_intcall32_regs_t client_request;
volatile unsigned char client_stack[CLIENT_STACK_SIZE]
    __attribute__((section(".client_stack"), aligned(16)));

static unsigned mix(unsigned value, unsigned salt) {
  return value ^ salt;
}

#ifdef OWNED32_FAR_ENTRY
static volatile unsigned far_site_placeholder;
#ifdef OWNED32_FAR_ENTRY_CS_RELATIVE
// With ES based 0x2000 bytes above DS, the same segment-relative offset
// names a different protected canary through each selector.
volatile unsigned client_far_canaries[0x801]
    __attribute__((section(".client_far_canaries"))) = {
    [0] = 0xd475a1c3u, [0x800] = 0xe475b2d4u};
#endif

// The debugger replaces the first eight bytes with a real LCALL and a near
// return. Give the site its own function and room for both instructions.
[[gnu::noinline, clang::optnone]] void client_far_site(void) {
  far_site_placeholder = 0x385a385a;
  far_site_placeholder = 0x385b385b;
}
#endif

static unsigned check_one(unsigned iteration, unsigned error_case) {
  unsigned tag = iteration * 0x101u;
  unsigned input_eax = 0x12340020u + iteration * 0x100u + error_case;
  unsigned input_ebx = 0x23450031u + tag;
  unsigned input_ecx = 0x34560042u + tag;
  unsigned input_edx = 0x45670053u + tag;
  unsigned input_esi = 0x56780064u + tag;
  unsigned input_edi = 0x67890075u + tag;
  unsigned input_ebp = 0x789a0086u + tag;
  client_request.eax = input_eax;
  client_request.ebx = input_ebx;
  client_request.ecx = input_ecx;
  client_request.edx = input_edx;
  client_request.esi = input_esi;
  client_request.edi = input_edi;
  client_request.ebp = input_ebp;
  client_request.eflags = error_case ? 0x00000081u : 0x00000041u;
  if (iteration == 0 && error_case == 0) {
    unsigned flags = __builtin_ia32_readeflags_u32();
    __builtin_ia32_writeeflags_u32(flags | 0x400u);
  }
  unsigned before_flags = __builtin_ia32_readeflags_u32();
  x86_intcall32(0x31, &client_request);

  unsigned live_flags = __builtin_ia32_readeflags_u32();
  unsigned flags_ok = (live_flags & 0x600u) == (before_flags & 0x600u);
  if (live_flags & 0x400u)
    __builtin_ia32_writeeflags_u32(live_flags & ~0x400u);
  unsigned expected_arithmetic = error_case ? 0x8d5u : 0x8d4u;
  unsigned expected_flags = (before_flags & ~0x8d5u) | expected_arithmetic;
  unsigned ok = client_request.eax == mix(input_eax, 0x01020304u) &&
                client_request.ebx == mix(input_ebx, 0x11111111u) &&
                client_request.ecx == mix(input_ecx, 0x22222222u) &&
                client_request.edx == mix(input_edx, 0x33333333u) &&
                client_request.esi == mix(input_esi, 0x44444444u) &&
                client_request.edi == mix(input_edi, 0x55555555u) &&
                client_request.ebp == mix(input_ebp, 0x66666666u) &&
                client_request.eflags == expected_flags && flags_ok;

#ifdef OWNED32_NEGATIVE
  if (iteration == 0 && error_case == 0)
    ok &= client_request.ebx == (mix(input_ebx, 0x11111111u) ^ 1u);
#endif

  return ok;
}

[[noreturn, gnu::section(".client.entry")]] void client_entry(void) {
  unsigned ok = 1;
#ifdef OWNED32_FAR_ENTRY
  for (unsigned visit = 0; visit < 4; ++visit)
    client_far_site();
#ifdef OWNED32_FAR_ENTRY_CS_RELATIVE
  ok &= client_far_canaries[0] == 0xd475a1c3u &&
        client_far_canaries[0x800] == 0xe475b2d4u;
#endif
#endif
  for (unsigned iteration = 0; iteration < 2; ++iteration) {
    ok &= check_one(iteration, 0);
    ok &= check_one(iteration, 1);
  }
  client_result = ok;

  /* A real INT 21h from this same ring-0 32-bit client enters the terminal
   * provider gate. If it returns, the terminal transfer failed. */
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
