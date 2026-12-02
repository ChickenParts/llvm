// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "layout.h"

#if CPL3_STACK16
#include <ia16intrin.h>
static ia16_regs32_t request;
#define CALL_INT31() __ia16_intcall32(0x31, &request)
#define RETURNED_FLAGS request.flags
typedef unsigned short chain_word;
#else
#include <x86interruptintrin.h>
static x86_intcall32_regs_t request;
#define CALL_INT31() x86_intcall32(0x31, &request)
#define RETURNED_FLAGS request.eflags
typedef unsigned int chain_word;
#endif

volatile unsigned char client_result;
unsigned char client_stack[ClientStackSize]
    __attribute__((aligned(16), section(".client_stack")));

[[noreturn, gnu::section(".client.entry")]] void client_entry(void) {
  static const unsigned char vectors[] = {0, 0x7f, 0x80, 0xff};
#if CPL3_STACK16
  request.ds = request.es = ClientData;
#endif
  unsigned ok = 1;
  for (unsigned i = 0; i < sizeof(vectors); ++i) {
    unsigned vector = vectors[i];
    request.eax = 0x0204;
    request.ebx = vector;
    CALL_INT31();
    ok &= !(RETURNED_FLAGS & 1) && request.ecx == ClientCode &&
          request.edx != 0;
    static struct __attribute__((packed)) {
      chain_word offset;
      unsigned short selector;
    } target;
    target.offset = (chain_word)request.edx;
    target.selector = (unsigned short)request.ecx;
    chain_word value = (chain_word)(0xfeed1234UL + vector);
    chain_word flags;
    // Test-only caller supplies the actual DPMI chain frame.
#if CPL3_STACK16
    __asm__ volatile("pushfw; lcallw *%2; pushfw; popw %1"
                     : "+a"(value), "=&r"(flags) : "m"(target) : "cc", "memory");
#else
    __asm__ volatile("pushfl; lcalll *%2; pushfl; popl %1"
                     : "+a"(value), "=&r"(flags) : "m"(target) : "cc", "memory");
#endif
    ok &= value == (chain_word)(0xfeed1235UL + vector) && (flags & 1);
  }
  client_result = ok ? 0x5a : 0x12;
  request.eax = 0xdec04c00UL;
  CALL_INT31();
  for (;;) {}
}
