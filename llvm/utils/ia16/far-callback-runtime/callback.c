#include <ia16intrin.h>

#ifdef TEST_CALL_ON_STACK_IF_CLEAR
#define TEST_CALL_ON_STACK 1
#endif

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

#ifdef TEST_PRIVATE_STACK
extern unsigned char private_bottom[] __attribute__((aligned(2)));
extern unsigned char private_top[] __attribute__((aligned(2)));
extern unsigned char private_scratch[12] __attribute__((aligned(2)));
extern unsigned short invoke_nested(void) __attribute__((address_space(5)));
volatile unsigned char nested_depth;
[[clang::ia16_private_stack(private_bottom, private_top, private_scratch)]]
#endif
#ifdef TEST_CALL_ON_STACK
#ifdef TEST_CALL_ON_STACK_IF_CLEAR
#define EXPECTED_IF 0
#else
#define EXPECTED_IF IA16_FLAGS_IF
#endif
extern unsigned char private_bottom[] __attribute__((aligned(2)));
extern unsigned char private_top[] __attribute__((aligned(2)));
extern unsigned short stack_target_offset(void) __attribute__((address_space(5)));
static __ia16_stack_function_t *stack_target_pointer(unsigned short cs) {
  union { __ia16_stack_function_t *function; unsigned short words[2]; } p;
  p.words[0] = stack_target_offset();
  p.words[1] = cs;
  return p.function;
}

[[clang::ia16_far]] unsigned short __watcall stack_target(unsigned short depth) {
  unsigned short ss, cs, sp;
  __asm__ volatile("movw %%ss, %0\n\tmovw %%cs, %1\n\tmovw %%sp, %2"
                   : "=r"(ss), "=r"(cs), "=r"(sp));
  if (ss != cs || sp < (unsigned short)(unsigned long)private_bottom ||
      sp >= (unsigned short)(unsigned long)private_top ||
      ((__ia16_read_flags() & IA16_FLAGS_IF) != EXPECTED_IF))
    callback_fail(0x34);
  volatile unsigned short outer = 0x5a3c;
  if (depth == 1) {
    unsigned short nested = __ia16_call_on_stack(
        cs, (unsigned short)(unsigned long)private_bottom, (unsigned short)(unsigned long)private_top,
        stack_target_pointer(cs), 2);
    if (nested != 0x7002 || outer != 0x5a3c)
      callback_fail(0x35);
  }
  return 0x7000 + depth;
}
#endif

[[clang::ia16_far, clang::ia16_loadds, clang::ia16_saveregs]]
void callback(void) {
#ifdef TEST_PRIVATE_STACK
  if (nested_depth) {
    ia16_interrupt_registers()->ax = 0x6969;
    return;
  }
  volatile unsigned short outer_local = 0x5a3c;
  nested_depth = 1;
  __builtin_ia16_sti();
  unsigned short nested_result = invoke_nested();
  unsigned short flags;
  __asm__ volatile("pushf\n\tpop %0\n\tcli" : "=r"(flags) :: "memory");
  nested_depth = 0;
  if (nested_result != 0x6969 || outer_local != 0x5a3c || !(flags & 0x200))
    callback_fail(0x33);
#endif
#ifdef TEST_CALL_ON_STACK
  unsigned short code_segment;
  __asm__ volatile("movw %%cs, %0" : "=r"(code_segment));
#ifdef TEST_CALL_ON_STACK_IF_CLEAR
  __builtin_ia16_cli();
#else
  __builtin_ia16_sti();
#endif
  unsigned short stack_result = __ia16_call_on_stack(
      code_segment, (unsigned short)(unsigned long)private_bottom, (unsigned short)(unsigned long)private_top,
      stack_target_pointer(code_segment), 1);
  unsigned short return_flags = __ia16_read_flags();
  __builtin_ia16_cli();
  if (stack_result != 0x7001 || (return_flags & IA16_FLAGS_IF) != EXPECTED_IF)
    callback_fail(0x36);
#endif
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
