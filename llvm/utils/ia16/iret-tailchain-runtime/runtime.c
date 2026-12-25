/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
#include <ia16intrin.h>

/* Keep each target pointer in its handler's own stack frame.  The nested call
 * must not overwrite the outer call's target. */
[[gnu::interrupt]] void ordinary_handler(ia16_interrupt_frame_ptr_t Frame) {
  ia16_saved_registers_ptr_t Saved = ia16_interrupt_registers();
  volatile unsigned long Target = 0x10000900ul;
  volatile unsigned short Cookie = 0x5a60;
  if (Cookie != 0x5a60)
    return;
  if (Saved->ax == 0x6000u) {
    Saved->ax = 0xa600u;
    Frame->flags |= 1u;
    return;
  }
  if (Saved->ax == 0x6002u) {
    Saved->ax = 0xa602u;
    __ia16_iret_tailchain(Target);
  }
  if (Saved->ax == 0x6003u) {
    Target = 0x10000940ul;
    Saved->ax = 0xa603u;
    Saved->bx = 0xb603u;
    Saved->cx = 0xc603u;
    Saved->dx = 0xd603u;
    Saved->si = 0xe603u;
    Saved->di = 0xf603u;
    Saved->bp = 0x1603u;
    Saved->ds = 0x3300u;
    Saved->es = 0x4300u;
    __ia16_iret_tailchain(Target);
  }
}

[[gnu::interrupt, clang::ia16_loadds]]
void loadds_handler(ia16_interrupt_frame_ptr_t Frame) {
  ia16_saved_registers_ptr_t Saved = ia16_interrupt_registers();
  volatile unsigned long Target = 0x10000a00ul;
  volatile unsigned short Cookie = 0x5a61;
  if (Cookie != 0x5a61)
    return;
  if (Saved->ax == 0x6100u) {
    Saved->ax = 0xa610u;
    Frame->flags |= 1u;
    return;
  }
  if (Saved->ax == 0x6102u) {
    Saved->ax = 0xa612u;
    __ia16_iret_tailchain(Target);
  }
  if (Saved->ax == 0x6103u) {
    Target = 0x10000a40ul;
    Saved->ax = 0xa613u;
    Saved->bx = 0xb613u;
    Saved->cx = 0xc613u;
    Saved->dx = 0xd613u;
    Saved->si = 0xe613u;
    Saved->di = 0xf613u;
    Saved->bp = 0x1613u;
    Saved->ds = 0x3310u;
    Saved->es = 0x4310u;
    __ia16_iret_tailchain(Target);
  }
}
