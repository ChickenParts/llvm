// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

typedef unsigned int u32;

extern void ProbeControl(void);

// Windows 95 DDK 0x0400 device descriptor block.
struct __attribute__((packed)) descriptor {
  u32 next;
  unsigned short sdk, device;
  unsigned char major, minor;
  unsigned short flags;
  char name[8];
  u32 order;
  void (*control)(void);
  u32 reserved[8];
};
_Static_assert(sizeof(struct descriptor) == 60, "DDB layout");

__attribute__((section("_LDATA"))) struct descriptor ProbeDDB = {
    .sdk = 0x0400, .device = 0x7eaf, .major = 1, .flags = 8,
    .name = "LLVMTEST", .order = 0xffffffff, .control = ProbeControl};

__attribute__((section("_LDATA"))) static volatile u32 initialized;

struct params {
  u32 internal1, vm, internal2, code;
  const u32 *input;
  u32 input_size;
  u32 *output;
  u32 output_size;
  u32 *returned;
  u32 remaining[3];
};
_Static_assert(sizeof(struct params) == 48, "DIOCParams layout");

__attribute__((section("_LTEXT"))) u32 probe_dispatch(u32 message,
                                                    struct params *p) {
  if (message == 1 || message == 0x1b) {
    initialized = 0x03860025;
    return 0;
  }
  if (message != 0x23)
    return 0;
  if (p->code == 0 || p->code == 0xffffffff)
    return 0;
  if (p->code != 37 || p->input_size != 4 || p->output_size != 4 ||
      !p->input || !p->output || !p->returned || initialized != 0x03860025)
    return 87;
  *p->output = initialized ^ *p->input;
  *p->returned = 4;
  return 0;
}
