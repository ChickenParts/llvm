/* Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
#include <ia16intrin.h>

extern void far_target(void);
extern volatile unsigned short fixture_error;

static void initialize(__ia16_regs *r) {
  r->ax = 0x1111; r->bx = 0x2222; r->cx = 0x3333; r->dx = 0x4444;
  r->si = 0x5555; r->di = 0x6666; r->bp = 0x7777;
  r->ds = 0x1234; r->es = 0x5678; r->flags = 0;
}

static int valid(const __ia16_regs *r) {
  return r->ax == 0xa111 && r->bx == 0xa222 && r->cx == 0xa333 &&
         r->dx == 0xa444 && r->si == 0xa555 && r->di == 0xa666 &&
         r->bp == 0xa777 && r->ds == 0xa123 && r->es == 0xa567 &&
         (r->flags & 0x0601) == 0x0401;
}

int probe_main(void) {
  __ia16_regs r;
  initialize(&r);
  __ia16_farcall(0x10000000UL | (unsigned short)&far_target, &r);
  if (fixture_error || !valid(&r)) return 1;
  initialize(&r);
  __ia16_intcall_push(0x60, 0xbeef, &r);
  if (fixture_error || !valid(&r)) return 2;
  return 0;
}
