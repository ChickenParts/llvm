// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <signal.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

static void handle_fpe(int signo) { _Exit(signo == SIGFPE ? 0 : 69); }

int main(int argc, char **argv) {
  if (argc != 3 || (strcmp(argv[2], "enabled") && strcmp(argv[2], "masked")))
    return 64;
  int operand_error = strcmp(argv[1], "operr") == 0;
  if (!operand_error && strcmp(argv[1], "inex"))
    return 64;
  int enable = strcmp(argv[2], "enabled") == 0;
  if (enable && signal(SIGFPE, handle_fpe) == SIG_ERR)
    return 69;

  uint32_t saved_fpcr, saved_fpsr;
  __asm__ volatile("fmove.l %%fpcr, %0\n\tfmove.l %%fpsr, %1"
                   : "=d"(saved_fpcr), "=d"(saved_fpsr));
  const uint32_t zero = 0;
  const uint32_t requested = enable ? (operand_error ? 0x2000 : 0x0200) : 0;
  uint32_t observed;
  __asm__ volatile("fmove.l %1, %%fpsr\n\tfmove.l %2, %%fpcr\n\t"
                   "fmove.l %%fpcr, %0"
                   : "=d"(observed)
                   : "d"(zero), "d"(requested));
  if (observed != requested)
    return 70;

  if (operand_error) {
    const uint32_t negative_one = UINT32_C(0xbf800000);
    __asm__ volatile("fmove.s %0, %%fp0\n\tfsqrt.x %%fp0, %%fp0"
                     :
                     : "m"(negative_one)
                     : "fp0");
  } else {
    const uint32_t one = UINT32_C(0x3f800000);
    const uint32_t three = UINT32_C(0x40400000);
    __asm__ volatile("fmove.s %0, %%fp0\n\tfmove.s %1, %%fp1\n\t"
                     "fdiv.x %%fp1, %%fp0"
                     :
                     : "m"(one), "m"(three)
                     : "fp0", "fp1");
  }

  uint32_t result_fpsr;
  __asm__ volatile("fmove.l %%fpsr, %0\n\t"
                   "fmove.l %1, %%fpcr\n\tfmove.l %2, %%fpsr"
                   : "=&d"(result_fpsr)
                   : "d"(saved_fpcr), "d"(saved_fpsr));
  if ((result_fpsr & (operand_error ? 0x80 : 0x08)) == 0)
    return 71;
  return enable ? 77 : 0;
}
