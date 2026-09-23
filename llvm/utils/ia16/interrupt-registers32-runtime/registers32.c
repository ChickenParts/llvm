#include <ia16intrin.h>

extern void e820_vector(void);
extern void fallback_vector(void);

__attribute__((target("arch=i386,no-x87"), noinline))
static __ia16_u32 mix_words(__ia16_u32 A, __ia16_u32 B, __ia16_u32 C,
                            __ia16_u32 D) {
  return ((A << 3) | (A >> 29)) ^ (B + 0x01010101UL) ^ (C - 0x02020202UL) ^
         (D ^ 0x03030303UL);
}

[[clang::ia16_interrupt_service32]]
__attribute__((target("arch=i386,no-x87")))
static void e820_service(ia16_saved_registers_ptr_t saved,
                         ia16_interrupt_frame_ptr_t frame,
                         ia16_interrupt_registers32_ptr_t state) {
  volatile __ia16_u32 pressure[8];
  pressure[0] = state->eax;
  pressure[1] = state->ebx;
  pressure[2] = state->ecx;
  pressure[3] = state->edx;
  pressure[4] = state->eax ^ state->ebx;
  pressure[5] = state->ecx ^ state->edx;
  pressure[6] = pressure[0] + pressure[3];
  pressure[7] = pressure[1] ^ pressure[2];

  if (state->eax != 0xa1a1e820UL) {
    state->eax = 0xbad00011UL;
    return;
  }
  if (state->ebx != 0xb2b23344UL) {
    state->eax = 0xbad00012UL;
    return;
  }
  if (state->ecx != 0xc3c35566UL || state->ecx < 20) {
    state->eax = 0xbad00013UL;
    return;
  }
  if (state->edx != 0x534d4150UL) {
    state->eax = 0xbad00014UL;
    return;
  }
  if (saved->ax != 0xe820) {
    state->eax = 0xbad00015UL;
    return;
  }
  if (state->ds != 0x3000 || state->es != 0x4000) {
    state->eax = 0xbad00016UL;
    return;
  }
  if (state->si != 0x99aa || state->di != 0xbbcc || state->bp != 0xddee) {
    state->eax = 0xbad00017UL;
    return;
  }
  if (state->flags != 0x0c47) {
    state->eax = 0xbad00018UL;
    return;
  }

  ia16_intrchain32(0x10000000UL | (unsigned short)e820_vector, state);

  __ia16_u32 mix = mix_words(pressure[4], pressure[5], pressure[6],
                             pressure[7]);
  if (mix != 0x898e8c58UL) {
    state->eax = 0xbad00021UL;
    return;
  }
  if (state->eax != 0x534d4150UL) {
    state->eax = 0xbad00022UL;
    return;
  }
  if (state->ebx != 0xb2b2beefUL) {
    state->eax = 0xbad00023UL;
    return;
  }
  if (state->ecx != 0xc3c30018UL) {
    state->eax = 0xbad00024UL;
    return;
  }
  if (state->edx != 0xd4d4eeffUL) {
    state->eax = 0xbad00025UL;
    return;
  }
  if (state->ds != 0x5000 || state->es != 0x6000) {
    state->eax = 0xbad00026UL;
    return;
  }
  if (state->si != 0x9aab || state->di != 0xbbcd || state->bp != 0xddf0) {
    state->eax = 0xbad00027UL;
    return;
  }
  if (state->flags != 0x0447) {
    state->eax = 0xbad00028UL;
    return;
  }

  (void)frame;
}

[[gnu::interrupt, clang::ia16_loadds]]
void int15_handler(ia16_interrupt_frame_ptr_t frame) {
  ia16_saved_registers_ptr_t saved = ia16_interrupt_registers();
  if (saved->ax == 0xe820) {
    ia16_interrupt_registers32_t state;
    e820_service(saved, frame,
                 (ia16_interrupt_registers32_ptr_t)&state);
  } else if ((saved->ax & 0xff00) == 0x8800) {
    saved->ax = 0x0040;
  } else if ((saved->ax & 0xff00) == 0xe800) {
    saved->ax = 0;
  } else {
    ia16_regs_t state = {saved->ax, saved->bx, saved->cx, saved->dx,
                         saved->si, saved->di, saved->bp, saved->ds,
                         saved->es, frame->flags};
    ia16_intrchain(0x10000000UL | (unsigned short)fallback_vector, &state);
    saved->ax = state.ax;
    saved->bx = state.bx;
    saved->cx = state.cx;
    saved->dx = state.dx;
    saved->si = state.si;
    saved->di = state.di;
    saved->bp = state.bp;
    saved->ds = state.ds;
    saved->es = state.es;
    frame->flags = state.flags;
  }
}
