#include <ia16intrin.h>

/* This object is linked into the callback's CS segment. The foreign caller
 * seeds the same offset through DS=3000 with 0xdead before the far call. */
volatile unsigned short callback_near_data = 0x2468;

typedef volatile ia16_saved_registers_t
    __attribute__((address_space(2))) *volatile_saved_registers_ptr_t;

__attribute__((noinline)) unsigned short callback_near_helper(void) {
  return callback_near_data;
}

__attribute__((noinline, noreturn)) static void callback_fail(unsigned char code) {
  __builtin_ia16_outb(0xf4, code);
  for (;;) {
  }
}

[[clang::ia16_far, clang::ia16_loadds, clang::ia16_saveregs]]
void callback(void) {
  volatile unsigned short local = callback_near_helper();
  if (local != 0x2468)
    callback_fail(0x31);

  volatile_saved_registers_ptr_t registers =
      (volatile_saved_registers_ptr_t)ia16_interrupt_registers();
  if (registers->es != 0x4000 || registers->ds != 0x3000 ||
      registers->ax != 0x1122 || registers->cx != 0x5566 ||
      registers->dx != 0x7788 || registers->bx != 0x3344 ||
      registers->si != 0x99aa || registers->di != 0xbbcc ||
      registers->bp != 0xddee)
    callback_fail(0x32);

  callback_near_data = 0x1357;
  registers->es = 0x1234;
  registers->di = 0x5678;
  registers->cx = 0x9abc;

#ifdef NEGATIVE_CONTROL
  /* The assembly oracle still expects the ordinary BX sentinel. This
   * deliberate guest mutation must be reported as a register failure. */
  registers->bx = 0xdead;
#endif
}
