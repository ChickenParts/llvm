// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

static volatile int calls;
static volatile int input = 2;

int step(int a, int n) {
  ++calls;
  return a == n;
}
int error(int a) { return -a; }
int use(int a, int b, int c, int d, int e) {
  return a + 2*b + 3*c + 4*d + 5*e;
}

extern int many_exits(int, int);
#define DECL(N) extern int f##N(int, int, int, int, int);
DECL(1) DECL(2) DECL(3) DECL(4) DECL(5)
DECL(6) DECL(7) DECL(8) DECL(9) DECL(10)

extern void w1(unsigned long, ia16_regs_t *);
extern void w2(unsigned long, ia16_regs_t *);
extern void w3(unsigned long, ia16_regs_t *);
extern void p1(unsigned short, ia16_regs_t *);
extern void p2(unsigned short, ia16_regs_t *);
extern void p3(unsigned short, ia16_regs_t *);
typedef ia16_regs_t __attribute__((address_space(2))) *ss_regs_t;
extern void c1(unsigned long, ss_regs_t);
extern void c2(unsigned long, ss_regs_t);
extern void c3(unsigned long, ss_regs_t);
extern void s1(unsigned long, ia16_regs_t *);
extern void s2(unsigned long, ia16_regs_t *);
extern void foreign_entry(void);
extern void chain_entry(void);
static ia16_regs_t state;

static void reset_state(void) {
  state.ax = 0x1111;
  state.bx = 0x2222;
  state.cx = 0x3333;
  state.dx = 0x4444;
  state.si = 0x5555;
  state.di = 0x6666;
  state.bp = 0x7777;
  state.ds = 0x3000;
  state.es = 0x4000;
  state.flags = 0;
}

static bool check_state(void) {
  return state.ax == 0xaaaa && state.bx == 0xbbbb && state.cx == 0xcccc &&
         state.dx == 0xdddd && state.si == 0xeeee && state.di == 0x9999 &&
         state.bp == 0x8888 && state.ds == 0x1234 && state.es == 0x2345 &&
         (state.flags & 0x401) == 0x401;
}

static bool check_chain_state(void) {
  return check_state() && !(state.flags & 0x0200);
}

int probe_main(void) {
  for (int n = 0; n <= 24; ++n) {
    calls = 0;
    if (many_exits(n, 0) != -n || calls != (n == 0 ? 24 : n))
      return 1;
  }
  calls = 0;
  if (many_exits(7, 1) != -7 || calls != 0)
    return 2;

  int a = input;
#define CHECK(N) if (f##N(a, 3, 4, 5, 6) != a + N + 6 + 12 + 20 + 30 + a*3 + 20 + 6) return 3
  CHECK(1); CHECK(2); CHECK(3); CHECK(4); CHECK(5);
  CHECK(6); CHECK(7); CHECK(8); CHECK(9); CHECK(10);

  unsigned long target = 0x10000000UL | (unsigned short)(unsigned long)foreign_entry;
  reset_state(); w1(target, &state); if (!check_state()) return 4;
  reset_state(); w2(target, &state); if (!check_state()) return 5;
  reset_state(); w3(target, &state); if (!check_state()) return 6;
  reset_state(); p1(0xbeef, &state); if (!check_state()) return 8;
  reset_state(); p2(0xbeef, &state); if (!check_state()) return 9;
  reset_state(); p3(0xbeef, &state); if (!check_state()) return 10;
  target = 0x10000000UL | (unsigned short)(unsigned long)chain_entry;
  ia16_regs_t local;
  reset_state(); state.flags = 0x0201; local = state;
  c1(target, (ss_regs_t)&local); state = local; if (!check_chain_state()) return 11;
  reset_state(); state.flags = 0x0201; local = state;
  c2(target, (ss_regs_t)&local); state = local; if (!check_chain_state()) return 12;
  reset_state(); state.flags = 0x0201; local = state;
  c3(target, (ss_regs_t)&local); state = local; if (!check_chain_state()) return 13;
  reset_state(); state.flags = 0x0201; s1(target, &state); if (!check_chain_state()) return 14;
  reset_state(); state.flags = 0x0201; s2(target, &state); if (!check_chain_state()) return 15;
  return 0;
}
