#include <ia16intrin.h>
extern unsigned short bottom[], top[], scratch[6], low_segment[];
extern volatile unsigned short __attribute__((address_space(7))) code_word;
extern unsigned char __attribute__((address_space(7))) code_bytes[];
extern unsigned short identity_far_cs(unsigned long);
typedef unsigned char __attribute__((address_space(7))) *cs_bytes;
typedef unsigned char __attribute__((address_space(2))) *ss_bytes;
extern void copy_cs_to_ss(ss_bytes, cs_bytes, unsigned short);
extern void move_cs(cs_bytes, cs_bytes, unsigned short);
extern void fill_cs(cs_bytes, unsigned char, unsigned short);
extern void copy_default_to_cs(cs_bytes, unsigned char *, unsigned short);
extern void move_far_to_cs(cs_bytes, unsigned long, unsigned short);
volatile unsigned short result __attribute__((section(".result")));
volatile unsigned short mode __attribute__((section(".mode")));
volatile unsigned long old_vector __attribute__((section(".oldvec")));
volatile unsigned short progress __attribute__((section(".progress")));
volatile unsigned short zero_offset;
volatile unsigned short depth;
unsigned char probe[4];

[[gnu::interrupt, clang::ia16_loadds(low_segment),
  clang::ia16_private_stack(bottom, top, scratch, low_segment)]]
void hma_interrupt(ia16_interrupt_frame_ptr_t frame) {
  if (depth) {
    depth = 2;
    return;
  }
  volatile unsigned short local = 0x1234;
  unsigned short stack_word = 0x1111;
  unsigned short __attribute__((address_space(7))) *same_offset_in_cs =
      (unsigned short __attribute__((address_space(7))) *)&stack_word;
  *same_offset_in_cs = 0x2222;
  depth = 1;
  __builtin_ia16_sti();
  __ia16_intcall_axbx(0x60, 0, 0);
  __builtin_ia16_cli();
  volatile unsigned short __far *far_code_word =
      (volatile unsigned short __far *)&code_word;
  volatile unsigned short __attribute__((address_space(7))) *null_cs =
      (volatile unsigned short __attribute__((address_space(7))) *)zero_offset;
  volatile unsigned short __far *null_far = (volatile unsigned short __far *)null_cs;
  progress = 1;
  if (code_word != 0x4321) goto done;
  progress = 2;
  if (*far_code_word != 0x4321) goto done;
  progress = 3;
  if (local != 0x1234) goto done;
  progress = 4;
  if (null_far != 0) goto done;
  progress = 5;
  if (depth != 2) goto done;
  progress = 6;
  if (stack_word != 0x1111) goto done;
  progress = 7;
  if (*same_offset_in_cs != 0x2222) goto done;
  progress = 8;
  if (identity_far_cs(0xfffe0000ul |
                      ((unsigned short)(unsigned long)far_code_word + 16u)) !=
      0x4321)
    goto done;
  progress = 9;
  fill_cs(code_bytes, 0, zero_offset);
  move_cs(code_bytes + 1, code_bytes, zero_offset);
  if (code_bytes[0] != 0x11 || code_bytes[1] != 0x22)
    goto done;
  move_cs(code_bytes + 1, code_bytes, 4);
  if (code_bytes[1] != 0x11 || code_bytes[2] != 0x22 ||
      code_bytes[3] != 0x33 || code_bytes[4] != 0x44)
    goto done;
  progress = 10;
  fill_cs((cs_bytes)0x4000, 0x5a, 0x8001);
  copy_cs_to_ss((ss_bytes)0x4000, (cs_bytes)0x4000, 0x8001);
  if (((ss_bytes)0x4000)[0] != 0x5a || ((ss_bytes)0x4000)[0x8000] != 0x5a)
    goto done;
  progress = 11;
  probe[0] = 0x12; probe[1] = 0x34; probe[2] = 0x56; probe[3] = 0x78;
  copy_default_to_cs(code_bytes, probe, 4);
  if (code_bytes[0] != 0x12 || code_bytes[1] != 0x34 ||
      code_bytes[2] != 0x56 || code_bytes[3] != 0x78)
    goto done;
  progress = 12;
  move_far_to_cs(code_bytes + 1,
                 0xfffe0000ul |
                     ((unsigned short)(unsigned long)(unsigned char __far *)code_bytes + 16u),
                 4);
  if (code_bytes[1] != 0x12 || code_bytes[2] != 0x34 ||
      code_bytes[3] != 0x56 || code_bytes[4] != 0x78)
    goto done;
  progress = 13;
  code_word = 0xabcd;
  if (*far_code_word == 0xabcd)
    result = 0x5aa5;
done:
  frame->flags &= (unsigned short)~1u;
  if (mode)
    __ia16_iret_tailchain(old_vector);
}

[[clang::ia16_far, clang::ia16_saveregs, clang::ia16_loadds(low_segment),
  clang::ia16_private_stack(bottom, top, scratch, low_segment)]]
void hma_callback(void) {
  ia16_saved_registers_ptr_t regs = ia16_interrupt_registers();
  volatile unsigned short local = 0x9876;
  if (regs->ds == 0x4000 && regs->es == 0x5000 &&
      local == 0x9876 && code_word == 0xabcd)
    result = 0xcafe;
}

void __far *const vectors[] __attribute__((section(".vectors"))) = {
    (void __far *)hma_interrupt, (void __far *)hma_callback};
