// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
__thread int initialized __attribute__((section(".tdata.first"))) = 7;
__thread int zero __attribute__((section(".tbss.zero")));
__thread unsigned char padding[0x9000]
    __attribute__((section(".tbss.padding")));
__thread int distant __attribute__((aligned(64), section(".tbss.distant")));
extern __thread int external;
extern void migrate(void) __attribute__((returns_twice));

int read_initial(void) { return initialized + external + zero; }
int *address_initial(void) { return &initialized; }
int *address_distant(void) { return &distant; }
int *address_external(void) { return &external; }
void change(int value) { zero = value; distant = value + 1; }
int read_distant(void) { return distant; }
int live(int a, int b, int c, int d, int e) {
  register int r1 __asm__("r1") = a;
  register int r2 __asm__("r2") = b;
  register int r3 __asm__("r3") = c;
  register int r4 __asm__("r4") = d;
  register int r5 __asm__("r5") = e;
  __asm__ volatile ("" : "+r"(r1), "+r"(r2), "+r"(r3), "+r"(r4), "+r"(r5)
                    : : "memory");
  int value = zero;
  __asm__ volatile ("" : "+r"(r1), "+r"(r2), "+r"(r3), "+r"(r4), "+r"(r5)
                    : "r"(value) : "memory");
  return r1 + 2*r2 + 3*r3 + 4*r4 + 5*r5 + value;
}
int across_switch(void) {
  int before = zero;
  migrate();
  return before + zero;
}
