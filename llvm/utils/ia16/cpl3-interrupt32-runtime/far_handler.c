// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "layout.h"

typedef volatile unsigned __attribute__((address_space(258))) ss_word;

enum {
  FarImage0 = 0x11223344u,
  FarImage1 = 0x55667788u,
  FarImage2 = 0x99aabbccu,
  FarImage3 = 0xddeeff00u,
  FarImage0Edited = 0xeeddccbbU,
  FarImage2Edited = 0xef113354U,
  FarImage3Edited = 0xddeeff5aU
};

volatile unsigned far_handler_calls
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_helper_calls
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_failure
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_frame_offset
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_return_eip
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_handler_return_cs
    __attribute__((section(".client.data"))) = 0;

// This ordinary near helper must remain a real C call at every test
// optimization level. It deliberately accesses the client's stack image
// through the explicit SS address space because client DS and SS differ.
__attribute__((noinline, section(".client.text")))
void far_handler_edit_image(ss_word *image) {
  if (image[0] != FarImage0 || image[1] != FarImage1 ||
      image[2] != FarImage2 || image[3] != FarImage3)
    far_handler_failure = 1;
  image[0] ^= 0xffffffffu;
  image[2] += image[1];
  image[3] ^= 0x5au;
  ++far_handler_helper_calls;
}

[[clang::x86_far_handler32, gnu::section(".client.text")]]
void far_handler(void) {
  ss_word *frame = (ss_word *)__builtin_frame_address(0);
  far_handler_frame_offset = (unsigned)frame;
  far_handler_return_eip = frame[1];
  far_handler_return_cs = frame[2];
  far_handler_edit_image(frame + 3);
  ++far_handler_calls;
}
