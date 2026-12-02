// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "layout.h"
#include <x86interruptintrin.h>

enum {
  FarImage0 = 0x11223344u,
  FarImage1 = 0x55667788u,
  FarImage2 = 0x99aabbccu,
  FarImage3 = 0xddeeff00u,
  FarImage0Edited = 0xeeddccbbU,
  FarImage2Edited = 0xef113354U,
  FarImage3Edited = 0xddeeff5aU,
  FarTrailer = 0x6a7b8c9du,
  FarStackCanary = 0x3c5aa5c3u
};

volatile unsigned client_result __attribute__((section(".client.data")));
unsigned char client_stack[ClientStackSize]
    __attribute__((aligned(16), section(".client_stack")));
static x86_intcall32_regs_t request;

volatile unsigned far_handler_iret_esp
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_iret_frame_eip
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_iret_frame_cs
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_iret_image[4]
    __attribute__((section(".client.data"))) = {0};
volatile unsigned far_handler_iret_ebx
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_iret_esi
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_iret_edi
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_iret_ebp
    __attribute__((section(".client.data"))) = 0;
volatile unsigned short far_handler_iret_cs
    __attribute__((section(".client.data"))) = 0;
volatile unsigned short far_handler_iret_ds
    __attribute__((section(".client.data"))) = 0;
volatile unsigned short far_handler_iret_es
    __attribute__((section(".client.data"))) = 0;
volatile unsigned short far_handler_iret_fs
    __attribute__((section(".client.data"))) = 0;
volatile unsigned short far_handler_iret_gs
    __attribute__((section(".client.data"))) = 0;
volatile unsigned short far_handler_iret_ss
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_iret_trailer
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_iret_guard
    __attribute__((section(".client.data"))) = 0;

volatile unsigned far_handler_lcall_esp
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_lcall_frame_eip
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_lcall_frame_cs
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_lcall_image[4]
    __attribute__((section(".client.data"))) = {0};
volatile unsigned far_handler_lcall_ebx
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_lcall_esi
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_lcall_edi
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_lcall_ebp
    __attribute__((section(".client.data"))) = 0;
volatile unsigned short far_handler_lcall_cs
    __attribute__((section(".client.data"))) = 0;
volatile unsigned short far_handler_lcall_ds
    __attribute__((section(".client.data"))) = 0;
volatile unsigned short far_handler_lcall_es
    __attribute__((section(".client.data"))) = 0;
volatile unsigned short far_handler_lcall_fs
    __attribute__((section(".client.data"))) = 0;
volatile unsigned short far_handler_lcall_gs
    __attribute__((section(".client.data"))) = 0;
volatile unsigned short far_handler_lcall_ss
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_lcall_trailer
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_lcall_guard
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_pass
    __attribute__((section(".client.data"))) = 0;

extern unsigned char far_handler_iret_frame_offset[];
extern unsigned char far_handler_lcall_stack_offset[];
extern unsigned char far_handler_resume_stack_offset[];
extern unsigned char far_handler_iret_continuation[];
extern unsigned char far_handler_lcall_return[];
extern void far_handler_lcall_probe(void);
extern void client_entry(void);
extern volatile unsigned far_handler_calls, far_handler_helper_calls;
extern volatile unsigned far_handler_failure, far_handler_frame_offset;
extern volatile unsigned far_handler_return_eip, far_handler_return_cs;

[[gnu::noinline, gnu::section(".client.text")]]
unsigned far_handler_iret_check(void) {
  unsigned expected_frame = (unsigned)far_handler_iret_frame_offset;
  unsigned expected_image[4] = {FarImage0Edited, FarImage1, FarImage2Edited,
                                FarImage3Edited};
  unsigned ok = far_handler_failure == 0 && far_handler_calls == 1 &&
                far_handler_helper_calls == 1 &&
                far_handler_frame_offset == expected_frame - 4 &&
                far_handler_return_eip ==
                    (unsigned)far_handler_iret_continuation &&
                far_handler_return_cs == ClientCode &&
                far_handler_iret_esp == expected_frame + 8 &&
                far_handler_iret_frame_eip ==
                    (unsigned)far_handler_iret_continuation &&
                far_handler_iret_frame_cs == ClientCode &&
                far_handler_iret_trailer == FarTrailer &&
                far_handler_iret_guard == FarStackCanary &&
                far_handler_iret_ebx == 0xb1b2b3b4u &&
                far_handler_iret_esi == 0xe1e2e3e4u &&
                far_handler_iret_edi == 0xf1f2f3f4u &&
                far_handler_iret_ebp == 0x13579bdfu &&
                far_handler_iret_cs == ClientCode &&
                far_handler_iret_ds == ClientData &&
                far_handler_iret_es == ClientData &&
                far_handler_iret_fs == ClientData &&
                far_handler_iret_gs == ClientStack &&
                far_handler_iret_ss == ClientStack;
  for (unsigned i = 0; i != 4; ++i)
    ok &= far_handler_iret_image[i] == expected_image[i];

  // Exercise a genuine CPL3 LCALL into the same handler after the synthetic
  // IRETD entry has verified its exact return frame.
  far_handler_lcall_probe();

  expected_frame = (unsigned)far_handler_lcall_stack_offset;
  expected_image[0] = FarImage0Edited;
  expected_image[1] = FarImage1;
  expected_image[2] = FarImage2Edited;
  expected_image[3] = FarImage3Edited;
  ok &= far_handler_failure == 0 && far_handler_calls == 2 &&
        far_handler_helper_calls == 2 &&
        far_handler_frame_offset == expected_frame - 12 &&
        far_handler_return_eip == (unsigned)far_handler_lcall_return &&
        far_handler_return_cs == ClientCode &&
        far_handler_lcall_esp == expected_frame &&
        far_handler_lcall_frame_eip == (unsigned)far_handler_lcall_return &&
        far_handler_lcall_frame_cs == ClientCode &&
        far_handler_lcall_trailer == FarTrailer &&
        far_handler_lcall_guard == FarStackCanary &&
        far_handler_lcall_ebx == 0xb1b2b3b4u &&
        far_handler_lcall_esi == 0xe1e2e3e4u &&
        far_handler_lcall_edi == 0xf1f2f3f4u &&
        far_handler_lcall_ebp == 0x13579bdfu &&
        far_handler_lcall_cs == ClientCode &&
        far_handler_lcall_ds == ClientData &&
        far_handler_lcall_es == ClientData &&
        far_handler_lcall_fs == ClientData &&
        far_handler_lcall_gs == ClientStack &&
        far_handler_lcall_ss == ClientStack;
  for (unsigned i = 0; i != 4; ++i)
    ok &= far_handler_lcall_image[i] == expected_image[i];
  far_handler_pass = ok;
  return ok;
}

[[noreturn, gnu::section(".client.entry")]] void client_entry(void) {
  unsigned ok = far_handler_pass;
  for (unsigned seq = 0; seq != 2; ++seq) {
    request = (x86_intcall32_regs_t){.eax = 0x12340006 + seq,
                                     .ebx = 0x2345002b,
                                     .ecx = 0x34560203,
                                     .edx = 0x45670405,
                                     .esi = 0x56780607,
                                     .edi = 0x67890809,
                                     .ebp = 0x789a0a0b,
                                     .eflags = 1};
    x86_intcall32(0x31, &request);
    ok &= request.eax == (0x1234c001 + seq) && request.ebx == 0x2345002b &&
          request.ecx == 0x34560203 && request.edx == 0x45670405 &&
          request.esi == 0x56780607 && request.edi == 0x67890809 &&
          request.ebp == 0x789a0a0b && (request.eflags & 0x3001) == seq;
  }
  client_result = ok ? 0x5a : 0x12;
  request.eax = 0xdec04c00;
  x86_intcall32(0x31, &request);
  __builtin_trap();
}
