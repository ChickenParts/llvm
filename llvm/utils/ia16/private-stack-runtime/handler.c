/*
 * Runtime oracle handler for the IA-16 private-stack interrupt contract.
 *
 * The assembly driver enters this function through a real INT instruction.
 * It deliberately uses a foreign SS/DS/ES and seeds all general registers
 * with sentinels.  The compiler-generated private prologue must move the
 * C body to the linker-provided stack, and the epilogue must copy the edited
 * register and hardware frames back before IRET or the terminal far jump.
 */

#include <ia16intrin.h>

extern char __resident_stack_bottom[] __attribute__((aligned(2)));
extern char __resident_stack_top[] __attribute__((aligned(2)));
extern char __resident_irq_scratch[16] __attribute__((aligned(2)));

/* The driver links this fixture at CS=07c0. */
#define RUNTIME_CS 0x07c0u
#define RETURN_IP 0x1100u
#define RECORDING_VECTOR_IP 0x0900u

#define GOLDEN_OLD_VECTOR_CS RUNTIME_CS
#define GOLDEN_OLD_VECTOR_IP RECORDING_VECTOR_IP
#define GOLDEN_OLD_VECTOR_FAR \
  (((unsigned long)GOLDEN_OLD_VECTOR_CS << 16) | GOLDEN_OLD_VECTOR_IP)

#define GOLDEN_AX 0x1111u
#define GOLDEN_BX 0x2222u
#define GOLDEN_CX 0x3333u
#define GOLDEN_DX 0x4444u
#define GOLDEN_SI 0x5555u
#define GOLDEN_DI 0x6666u
#define GOLDEN_BP 0x7777u
#define GOLDEN_DS 0x8888u
#define GOLDEN_ES 0x9999u
#define GOLDEN_CS RUNTIME_CS
#define GOLDEN_IP RETURN_IP

/* Entry flags have DF set and IF/TF clear.  The body sets CF in the frame. */
#define GOLDEN_ENTRY_FLAGS 0x04c2u
#define GOLDEN_TAIL_FLAGS  0x04c2u
#define GOLDEN_IRET_FLAGS  0x04c3u

#define ENTRY_AX 0xa111u
#define ENTRY_BX 0xb222u
#define ENTRY_CX 0xc333u
#define ENTRY_DX 0xd444u
#define ENTRY_SI 0xe555u
#define ENTRY_DI 0xf666u
#define ENTRY_BP 0x1777u
#define ENTRY_DS 0x3000u
#define ENTRY_ES 0x4000u

#define RESIDENT_MODE_IRET 0u
#define RESIDENT_MODE_TAIL 1u

volatile unsigned char resident_mode;
volatile unsigned char entry_observed;
volatile unsigned short body_flags_observed;

#ifdef TEST_NESTED
volatile unsigned char nested_depth, nested_ok;
volatile unsigned short nested_entry_ss, nested_entry_sp;
#endif

extern unsigned short probe_body_flags(void) __attribute__((address_space(5)));

static unsigned resident_helper(unsigned a, unsigned b) {
  volatile unsigned local_a = a + 1u;
  volatile unsigned local_b = b - 1u;
  volatile unsigned local_c = local_a ^ local_b;
  (void)local_c;
  return local_a + local_b;
}

/* Keep this function in its own link section: the driver returns to 07c0:0100
 * after either normal IRET or the recording vector's IRET. */
[[gnu::interrupt, clang::ia16_loadds,
  clang::ia16_private_stack(__resident_stack_bottom, __resident_stack_top,
                            __resident_irq_scratch),
  gnu::section(".text.isr")]]
void resident_isr(ia16_interrupt_frame_ptr_t frame) {
  ia16_saved_registers_ptr_t regs = ia16_interrupt_registers();

#ifdef TEST_NESTED
  unsigned long interrupted = ia16_interrupted_stack();
  if (nested_depth) {
    nested_ok = interrupted == (((unsigned long)nested_entry_ss << 16) |
                                 (unsigned short)(nested_entry_sp - 6u));
    regs->ax = 0x6969u;
    return;
  }
#ifdef TEST_SAME_SEGMENT_FOREIGN
  const unsigned short outer_ss = RUNTIME_CS;
#else
  const unsigned short outer_ss = 0x2000u;
#endif
  volatile unsigned short outer_local = 0x5a3cu;
  unsigned short returned_ax;
  nested_depth = 1;
  // The fixture links these globals into CS in every memory model. Keep
  // the SP capture and INT together so they observe the same stack top.
  __asm__ volatile("movw %%ss, %%cs:nested_entry_ss\n\t"
                   "movw %%sp, %%cs:nested_entry_sp\n\t"
                   "sti\n\tint $0x60\n\tcli"
                   : "=a"(returned_ax) : "0"(0x3434u) : "cc", "memory");
  if (returned_ax != 0x6969u || outer_local != 0x5a3cu ||
      interrupted != (((unsigned long)outer_ss << 16) | (unsigned short)OLD_SP) ||
      ia16_interrupted_stack() != interrupted)
    nested_ok = 0;
  nested_depth = 0;
#endif

  /* This call must observe DF clear, with IF and TF still masked. */
  body_flags_observed = probe_body_flags();

  entry_observed =
      regs->ax == ENTRY_AX && regs->bx == ENTRY_BX &&
      regs->cx == ENTRY_CX && regs->dx == ENTRY_DX &&
      regs->si == ENTRY_SI && regs->di == ENTRY_DI &&
      regs->bp == ENTRY_BP && regs->ds == ENTRY_DS &&
      regs->es == ENTRY_ES;

  regs->ax = GOLDEN_AX;
  regs->bx = GOLDEN_BX;
  regs->cx = GOLDEN_CX;
  regs->dx = GOLDEN_DX;
  regs->si = GOLDEN_SI;
  regs->di = GOLDEN_DI;
  regs->bp = GOLDEN_BP;
  regs->ds = GOLDEN_DS;
  regs->es = GOLDEN_ES;

  volatile unsigned local_sum = resident_helper(regs->cx, regs->dx);
  (void)local_sum;

  frame->ip = GOLDEN_IP;
  frame->cs = GOLDEN_CS;
  frame->flags = (frame->flags & 0xfffeu) | 0x0001u;

  if (resident_mode == RESIDENT_MODE_TAIL)
    __ia16_iret_tailchain(GOLDEN_OLD_VECTOR_FAR);
}
