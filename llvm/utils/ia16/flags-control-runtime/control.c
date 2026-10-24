// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>

typedef unsigned char u8;
typedef unsigned short u16;
typedef __ia16_u32 u32;

enum {
  FlagTF = 1u << 8,
  FlagIF = 1u << 9,
  FlagDF = 1u << 10,
  FlagControlMask = 0x7700, /* TF, IF, DF, NT, and IOPL. */
  EFlagVM = 1UL << 17,
  EFlagAC = 1UL << 18,
  EFlagID = 1UL << 21,
  EFlagControlMask = 0x00267700UL,
  ResultNo386 = 0x11,
  ResultFlags16Start = 0x20,
  ResultFlags16DF = 0x21,
  ResultFlags16IF = 0x22,
  ResultFlags16Restore = 0x23,
  ResultEFlagsStart = 0x30,
  ResultEFlagsDF = 0x31,
  ResultEFlagsIF = 0x32,
  ResultEFlagsRestore = 0x33,
};

struct flags_control_receipt {
  u16 flags16_before;
  u16 flags16_df_observed;
  u16 flags16_if_observed;
  u16 flags16_restored;
  u32 eflags_before;
  u32 eflags_df_observed;
  u32 eflags_if_observed;
  u32 eflags_restored;
  u16 result;
};

volatile struct flags_control_receipt flags_control_receipt = {0};

extern u16 fixture_386_flags_probe(void);

/* Exercise DF through the 8086 API. The capture asm is the next C statement
 * after the setter, and CLD runs before this function executes ordinary C
 * again. The marker lets reviewers inspect that interval in each .s output. */
static __attribute__((noinline)) u16 probe_flags16(void) {
  const u16 before = __ia16_read_flags();
  const u16 request_df = before | FlagDF;
  const u16 request_if = before | FlagIF;
  u16 after_df;
  u16 after_if;
  u16 restored;

  flags_control_receipt.flags16_before = before;
  if (before & (FlagTF | FlagIF | FlagDF))
    return ResultFlags16Start;

  __asm__ volatile("# FLAGS_CONTROL_DF16_BEGIN" ::: "memory");
  __ia16_write_flags(request_df);
  __asm__ volatile("pushfw\n\tpopw %0\n\tcld\n\t"
                   "# FLAGS_CONTROL_DF16_END"
                   : "=r"(after_df)
                   :
                   : "cc", "dirflag", "memory");
  flags_control_receipt.flags16_df_observed = after_df;

  __ia16_write_flags(request_if);
  __asm__ volatile("pushfw\n\tpopw %0\n\tcli"
                   : "=r"(after_if)
                   :
                   : "cc", "memory");
  flags_control_receipt.flags16_if_observed = after_if;

  /* Restore the entry controls before evaluating any test result. */
  __ia16_write_flags(before);
  restored = __ia16_read_flags();
  flags_control_receipt.flags16_restored = restored;

  if ((after_df & FlagDF) == 0 ||
      ((after_df ^ before) & (FlagControlMask & ~FlagDF)) != 0)
    return ResultFlags16DF;
  if ((after_if & FlagIF) == 0 ||
      ((after_if ^ before) & (FlagControlMask & ~FlagIF)) != 0)
    return ResultFlags16IF;
  if (((restored ^ before) & FlagControlMask) != 0)
    return ResultFlags16Restore;
  return 0;
}

/* Called only after the 8086-safe FLAGS preflight proves i386 instructions
 * are available. The 32-bit capture uses memory after POPFD restored SP, then
 * executes CLD in the same asm before ordinary C resumes. */
static __attribute__((noinline, target("arch=i386"))) u16 probe_eflags32(void) {
  const u32 before = __ia16_read_eflags();
  const u32 request_df = before | (1UL << 10);
  const u32 request_if = before | (1UL << 9);
  u32 after_df;
  u32 after_if;
  u32 restored;

  flags_control_receipt.eflags_before = before;
  if (before & (FlagTF | FlagIF | FlagDF | EFlagVM))
    return ResultEFlagsStart;

  __asm__ volatile("# FLAGS_CONTROL_DF32_BEGIN" ::: "memory");
  __ia16_write_eflags(request_df);
  __asm__ volatile("pushfl\n\tpopl %%eax\n\tmovl %%eax, %0\n\tcld\n\t"
                   "# FLAGS_CONTROL_DF32_END"
                   : "=m"(after_df)
                   :
                   : "eax", "cc", "dirflag", "memory");
  flags_control_receipt.eflags_df_observed = after_df;

  __ia16_write_eflags(request_if);
  __asm__ volatile("pushfl\n\tpopl %%eax\n\tmovl %%eax, %0\n\tcli"
                   : "=m"(after_if)
                   :
                   : "eax", "cc", "memory");
  flags_control_receipt.eflags_if_observed = after_if;

  __ia16_write_eflags(before);
  restored = __ia16_read_eflags();
  flags_control_receipt.eflags_restored = restored;

  if ((after_df & FlagDF) == 0 ||
      ((after_df ^ before) & (EFlagControlMask & ~(1UL << 10))) != 0)
    return ResultEFlagsDF;
  if ((after_if & FlagIF) == 0 ||
      ((after_if ^ before) & (EFlagControlMask & ~(1UL << 9))) != 0)
    return ResultEFlagsIF;
  if (((restored ^ before) & EFlagControlMask) != 0)
    return ResultEFlagsRestore;
  return 0;
}

u16 control_probe_main(void) {
  u16 result = probe_flags16();
  if (result != 0)
    return result;

  /* This test-only 8086 assembly probe restores FLAGS and checks the
   * reversible IOPL/NT challenge. EFLAGS instructions stay behind this gate. */
  if (fixture_386_flags_probe() != 0x7000)
    return ResultNo386;

  return probe_eflags32();
}
