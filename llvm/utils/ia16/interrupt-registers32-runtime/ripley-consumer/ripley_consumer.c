//===-- ripley_consumer.c - IA-16 RIPLey service equivalence ---*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// Independent C implementation of RIPLey's INT 15h E820 behavior at
// ChickenParts/RIPLey@627f07d4318d46c9939bba8f0d8ab6794c8826fd
// (src/floppy_int15.S). The runner gets the licensed probe from that commit.
//
//===----------------------------------------------------------------------===//
#include <ia16intrin.h>

struct ripley_floppy_config {
  unsigned short image_segment;
  unsigned short memory_kib;
  unsigned short service_segment;
  __ia16_u32 extended_base;
};

volatile struct ripley_floppy_config floppy_config = {
    /* BIOS conventional-memory baseline for this standalone probe. */
    0x1000, 640, 0x1000, 0};
volatile unsigned short floppy_extended_kib = 13920;
extern volatile __ia16_u32 floppy_old15;

extern void ripley_fallback_vector(void);

static void store_es_u32(unsigned short Segment, unsigned short Offset,
                         __ia16_u32 Value) {
  __builtin_ia16_far_store_i16(Segment, Offset, (unsigned short)Value);
  __builtin_ia16_far_store_i16(
      Segment, (unsigned short)(Offset + 2), (unsigned short)(Value >> 16));
}

[[clang::ia16_interrupt_service32]]
__attribute__((target("arch=i386,no-x87")))
static void ripley_e820_service(ia16_saved_registers_ptr_t Saved,
                                ia16_interrupt_frame_ptr_t Frame,
                                ia16_interrupt_registers32_ptr_t State) {
  (void)Saved;
  (void)Frame;

  if (State->eax != 0xe820UL || State->edx != 0x534d4150UL ||
      State->ecx < 20UL || State->ebx > 3UL || State->di > 0xffe8)
    goto BadRequest;

  __ia16_u32 Base;
  __ia16_u32 Length;
  __ia16_u32 Type;
  __ia16_u32 Next;
  switch ((unsigned short)State->ebx) {
  case 0:
    Base = 0;
    Length = (__ia16_u32)floppy_config.memory_kib << 10;
    Type = 1;
    Next = 1;
    break;
  case 1:
    Base = (__ia16_u32)floppy_config.memory_kib << 10;
    Length = 0x00100000UL - Base;
    Type = 2;
    Next = 2;
    break;
  case 2:
    Base = 0x00100000UL;
    Length = (__ia16_u32)floppy_extended_kib << 10;
    Type = 1;
    Next = 3;
    break;
  default:
    Length = (__ia16_u32)floppy_extended_kib << 10;
    Base = 0x00100000UL + Length;
    Length = 0x01000000UL - Base;
    Type = 2;
    Next = 0;
    break;
  }

  store_es_u32(State->es, State->di, Base);
  store_es_u32(State->es, (unsigned short)(State->di + 4), 0);
  store_es_u32(State->es, (unsigned short)(State->di + 8), Length);
  store_es_u32(State->es, (unsigned short)(State->di + 12), 0);
  store_es_u32(State->es, (unsigned short)(State->di + 16), Type);
  if (State->ecx >= 24UL)
    store_es_u32(State->es, (unsigned short)(State->di + 20), 1);

  State->eax = 0x534d4150UL;
  State->ecx = State->ecx >= 24UL ? 24UL : 20UL;
  State->ebx = Next;
#ifdef IA16_RIPLEY_CORRUPT_FINAL_CONTINUATION
  // Negative control: the pinned probe must reject nonzero high EBX even
  // though the low continuation word is zero after the final record.
  if (Next == 0)
    State->ebx = 0x00010000UL;
#endif
  State->flags &= (unsigned short)~1u;
  return;

BadRequest:
  State->flags |= 1u;
}

[[gnu::interrupt, clang::ia16_loadds]]
void ripley_int15_handler(ia16_interrupt_frame_ptr_t Frame) {
  ia16_saved_registers_ptr_t Saved = ia16_interrupt_registers();
  if ((Saved->ax & 0xff00) == 0x8800) {
    Saved->ax = floppy_extended_kib;
    Frame->flags &= (unsigned short)~1u;
  } else if (Saved->ax == 0xe801) {
    Saved->ax = floppy_extended_kib;
    Saved->cx = floppy_extended_kib;
    Saved->bx = 0;
    Saved->dx = 0;
    Frame->flags &= (unsigned short)~1u;
  } else if (Saved->ax == 0xe820) {
    ia16_interrupt_registers32_t State;
    ripley_e820_service(Saved, Frame,
                        (ia16_interrupt_registers32_ptr_t)&State);
  } else {
    ia16_regs_t State = {Saved->ax, Saved->bx, Saved->cx, Saved->dx,
                         Saved->si, Saved->di, Saved->bp, Saved->ds,
                         Saved->es, Frame->flags};
    ia16_intrchain(floppy_old15, &State);
    Saved->ax = State.ax;
    Saved->bx = State.bx;
    Saved->cx = State.cx;
    Saved->dx = State.dx;
    Saved->si = State.si;
    Saved->di = State.di;
    Saved->bp = State.bp;
    Saved->ds = State.ds;
    Saved->es = State.es;
    Frame->flags = State.flags;
  }
}

// DISPATCH-LABEL: ripley_int15_handler:
// DISPATCH-NOT: movl
// DISPATCH-NOT: pushl
// DISPATCH: callw ripley_e820_service
// DISPATCH-NOT: movl
// DISPATCH-NOT: pushl
// DISPATCH: iretw
// SERVICE-LABEL: ripley_e820_service:
// SERVICE: movl
