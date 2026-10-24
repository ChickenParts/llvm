/* Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 */
#include <ia16intrin.h>

typedef unsigned short u16;
typedef __ia16_u32 u32;

enum {
  ResultPass = 0,
  ResultNo386 = 0x11,
  ResultNoAC = 0x12,
  ResultNoCPUID = 0x13,
  ResultFlags16Failure = 0x20,
  ResultEFlagsFailure = 0x21,
  ResultCPUIDFailure = 0x22,
};

enum {
  FlagsCF = 1u << 0,
  FlagsZF = 1u << 6,
  FlagsTF = 1u << 8,
  FlagsIF = 1u << 9,
  FlagsDF = 1u << 10,
  FlagsStatusMask = 0x08d5,
  FlagsControlMask = 0x0700,
  FlagsRestoreMask = 0x0fd5,
};

#define EFlagsAC ((u32)0x00040000UL)
#define EFlagsID ((u32)0x00200000UL)
#define EFlagsRestoreMask ((u32)0x00247700UL)

/* All fields are 16-bit words so the debugger receipt has stable offsets even
 * in the target's 16-bit memory model.  The offsets are documented in the
 * accompanying README. */
struct flags_runtime_receipt {
  u16 magic;
  u16 version;
  u16 result;
  u16 cpu_flags_diff;
  u16 flags16_before;
  u16 flags16_target;
  u16 flags16_observed;
  u16 flags16_restored;
  u16 flags16_control_before;
  u16 flags16_control_after;
  u16 eflags_before_low;
  u16 eflags_before_high;
  u16 eflags_after_ac_low;
  u16 eflags_after_ac_high;
  u16 eflags_restored_ac_low;
  u16 eflags_restored_ac_high;
  u16 eflags_after_id_low;
  u16 eflags_after_id_high;
  u16 eflags_restored_id_low;
  u16 eflags_restored_id_high;
  u16 eflags_probe_bits;
  u16 cpuid_called;
  u16 cpuid_max_leaf_low;
  u16 cpuid_max_leaf_high;
  u16 cpuid_ebx_low;
  u16 cpuid_ebx_high;
  u16 cpuid_ecx_low;
  u16 cpuid_ecx_high;
  u16 cpuid_edx_low;
  u16 cpuid_edx_high;
  u16 harness_checks;
  u16 boot_flags;
  u16 c_entry_flags;
  u16 c_return_flags;
  u16 boot_ss;
  u16 boot_sp;
  u16 c_entry_ss;
  u16 c_entry_sp;
  u16 c_return_ss;
  u16 c_return_sp;
  u16 boot_ds;
  u16 boot_es;
  u16 c_entry_ds;
  u16 c_entry_es;
  u16 c_return_ds;
  u16 c_return_es;
  u16 boot_cs;
  u16 c_return_cs;
};

volatile struct flags_runtime_receipt flags_runtime_receipt
    __attribute__((used)) = {0};

/* This assembly probe uses only 8086 instructions.  It toggles IOPL/NT bits
 * in a reversible POPF challenge and restores the exact saved FLAGS image. */
extern u16 fixture_386_flags_probe(void);

static __attribute__((noinline)) u16 probe_flags16(void) {
  u16 before = __ia16_read_flags();
  u16 target = before ^ (FlagsCF | FlagsZF);
  __ia16_write_flags(target);
  u16 observed = __ia16_read_flags();
  __ia16_write_flags(before);
  u16 restored = __ia16_read_flags();

  flags_runtime_receipt.flags16_before = before;
  flags_runtime_receipt.flags16_target = target;
  flags_runtime_receipt.flags16_observed = observed;
  flags_runtime_receipt.flags16_restored = restored;
  flags_runtime_receipt.flags16_control_before = before & FlagsControlMask;
  flags_runtime_receipt.flags16_control_after = restored & FlagsControlMask;

  if (before & (FlagsTF | FlagsDF))
    return ResultFlags16Failure;
  if (((observed ^ target) & FlagsStatusMask) != 0)
    return ResultFlags16Failure;
  if (((observed ^ before) & FlagsControlMask) != 0)
    return ResultFlags16Failure;
  if (((restored ^ before) & FlagsRestoreMask) != 0)
    return ResultFlags16Failure;
  return ResultPass;
}

/* The test caller enters this function only after the reversible FLAGS
 * challenge established a 386-or-later real-mode execution environment. */
static __attribute__((noinline, target("arch=i386"))) u16 probe_eflags32(void) {
  const u32 restore_mask = EFlagsRestoreMask;
  u32 before = __ia16_read_eflags();
  u32 try_ac = before ^ EFlagsAC;
  __ia16_write_eflags(try_ac);
  u32 after_ac = __ia16_read_eflags();
  __ia16_write_eflags(before);
  u32 restored_ac = __ia16_read_eflags();

  u32 try_id = before ^ EFlagsID;
  __ia16_write_eflags(try_id);
  u32 after_id = __ia16_read_eflags();
  __ia16_write_eflags(before);
  u32 restored_id = __ia16_read_eflags();

  u16 bits = 0;
  if (((after_ac ^ before) & EFlagsAC) != 0)
    bits |= 1;
  if (((after_id ^ before) & EFlagsID) != 0)
    bits |= 2;
  if (((after_ac ^ try_ac) & (restore_mask & ~EFlagsAC)) != 0 ||
      ((after_id ^ try_id) & (restore_mask & ~EFlagsID)) != 0 ||
      (((restored_ac ^ before) | (restored_id ^ before)) & restore_mask) != 0)
    bits |= 4;

  flags_runtime_receipt.eflags_before_low = (u16)before;
  flags_runtime_receipt.eflags_before_high = (u16)(before >> 16);
  flags_runtime_receipt.eflags_after_ac_low = (u16)after_ac;
  flags_runtime_receipt.eflags_after_ac_high = (u16)(after_ac >> 16);
  flags_runtime_receipt.eflags_restored_ac_low = (u16)restored_ac;
  flags_runtime_receipt.eflags_restored_ac_high = (u16)(restored_ac >> 16);
  flags_runtime_receipt.eflags_after_id_low = (u16)after_id;
  flags_runtime_receipt.eflags_after_id_high = (u16)(after_id >> 16);
  flags_runtime_receipt.eflags_restored_id_low = (u16)restored_id;
  flags_runtime_receipt.eflags_restored_id_high = (u16)(restored_id >> 16);
  flags_runtime_receipt.eflags_probe_bits = bits;
  return bits;
}

/* CPUID is isolated in a separate i486-targeted, non-inlined function and is
 * reached only when the EFLAGS ID bit proved the instruction is available. */
static __attribute__((noinline, target("arch=i486"))) u16 probe_cpuid_leaf0(void) {
  u32 max_leaf;
  u32 vendor_ebx;
  u32 vendor_ecx;
  u32 vendor_edx;

  __ia16_cpuid(0, &max_leaf, &vendor_ebx, &vendor_ecx, &vendor_edx);

  flags_runtime_receipt.cpuid_called = 1;
  flags_runtime_receipt.cpuid_max_leaf_low = (u16)max_leaf;
  flags_runtime_receipt.cpuid_max_leaf_high = (u16)(max_leaf >> 16);
  flags_runtime_receipt.cpuid_ebx_low = (u16)vendor_ebx;
  flags_runtime_receipt.cpuid_ebx_high = (u16)(vendor_ebx >> 16);
  flags_runtime_receipt.cpuid_ecx_low = (u16)vendor_ecx;
  flags_runtime_receipt.cpuid_ecx_high = (u16)(vendor_ecx >> 16);
  flags_runtime_receipt.cpuid_edx_low = (u16)vendor_edx;
  flags_runtime_receipt.cpuid_edx_high = (u16)(vendor_edx >> 16);

  /* Validate the leaf-0 response without embedding a CPU vendor database. */
  return max_leaf != 0 && (vendor_ebx | vendor_ecx | vendor_edx) != 0;
}

u16 test_main(void) {
  flags_runtime_receipt.magic = 0xf242;
  flags_runtime_receipt.version = 1;
  flags_runtime_receipt.result = 0xffff;

  u16 status = probe_flags16();
  if (status != ResultPass) {
    flags_runtime_receipt.result = status;
    return status;
  }

  u16 cpu_flags_diff = fixture_386_flags_probe();
  flags_runtime_receipt.cpu_flags_diff = cpu_flags_diff;
  if (cpu_flags_diff != 0x7000) {
    flags_runtime_receipt.result = ResultNo386;
    return ResultNo386;
  }

  u16 eflags_bits = probe_eflags32();
  if (eflags_bits & 4) {
    flags_runtime_receipt.result = ResultEFlagsFailure;
    return ResultEFlagsFailure;
  }
  if ((eflags_bits & 1) == 0) {
    flags_runtime_receipt.result = ResultNoAC;
    return ResultNoAC;
  }
  if ((eflags_bits & 2) == 0) {
    flags_runtime_receipt.result = ResultNoCPUID;
    return ResultNoCPUID;
  }
  if (!probe_cpuid_leaf0()) {
    flags_runtime_receipt.result = ResultCPUIDFailure;
    return ResultCPUIDFailure;
  }

  flags_runtime_receipt.result = ResultPass;
  return ResultPass;
}
