//===- boot.c - IA-16 MBR and FAT VBR execution fixture ---------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <ia16intrin.h>

extern unsigned char __stack_end[] __attribute__((aligned(2)));
extern unsigned char __entry_scratch[28] __attribute__((aligned(2)));

[[noreturn]] static inline void finish(unsigned char status) {
  __builtin_ia16_outb(0xf4, status);
  for (;;)
    __builtin_ia16_hlt();
}

[[noreturn, clang::ia16_raw_entry(__stack_end, IA16_ENTRY_SEGMENT_ZERO,
                                 IA16_ENTRY_SEGMENT_ZERO, IA16_ENTRY_CLEAR_DF,
                                 0, IA16_ENTRY_CAPTURE_INCOMING,
                                 __entry_scratch), gnu::section(".boot")]]
void boot(ia16_entry_snapshot_t incoming) {
#ifdef BOOT_FLOPPY
  finish((unsigned char)incoming.dx == 0 ? 0x10 : 0x11);
#else
  if ((unsigned char)incoming.dx != 0x80)
    finish(0x11);
#ifdef BOOT_MBR
  // The test partition begins at LBA 1, CHS 0:0:2. Read into a scratch
  // sector so the BIOS does not overwrite the currently executing MBR.
  ia16_regs_t read = {.ax = 0x0201, .bx = 0x7e00, .cx = 2, .dx = 0x80};
  __ia16_intcall(0x13, (ia16_regs_t __attribute__((address_space(2))) *)&read);
  if (read.flags & 1)
    finish(0x12);
  __builtin_ia16_context_transfer(0, 0, 0, 0x80, 0, 0, 0, 0, 0, 0,
                                  0x7c00, 0x07e0, 0, 0);
#else
  if (incoming.cs == 0x07e0) {
    // The VBR is executing from scratch. Move it to its conventional BIOS
    // load address before reentering with the drive number still in DL.
    volatile unsigned short *const dest = (volatile unsigned short *)0x7c00u;
    const volatile unsigned short *const src =
        (const volatile unsigned short *)0x7e00u;
    for (unsigned i = 0; i != 256; ++i)
      dest[i] = src[i];
    __builtin_ia16_context_transfer(0, 0, 0, 0x80, 0, 0, 0, 0, 0, 0,
                                    0x7c00, 0, 0x7c00, 0);
  }
  finish(0x10);
#endif
#endif
}
