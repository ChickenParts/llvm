//===- X86IA16CPUFloor.h - IA-16 instruction generation floors -*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_X86_MCTARGETDESC_X86IA16CPUFLOOR_H
#define LLVM_LIB_TARGET_X86_MCTARGETDESC_X86IA16CPUFLOOR_H

#include "X86BaseInfo.h"
#include "X86MCTargetDesc.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/MCInstrInfo.h"
#include "llvm/MC/MCRegisterInfo.h"
#include "llvm/MC/MCSubtargetInfo.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/TargetParser/X86IA16CPU.h"

namespace llvm {

enum class X86IA16CPUFloor : unsigned {
  Baseline8086,
  I80186,
  I80286,
  I80386,
  I80486,
  Post80486,
  InvalidSpecialRegister,
};

inline bool isX86IA16TwoByte286Opcode(unsigned BaseOpcode, unsigned Form) {
  if (BaseOpcode == 0x00 || BaseOpcode == 0x02 ||
      BaseOpcode == 0x03 || BaseOpcode == 0x06)
    return true;

  if (BaseOpcode != 0x01)
    return false;

  // The 0F 01 group mixes the original 286 descriptor-table and machine-
  // status operations with fixed ModR/M encodings added by much later CPUs.
  // Admit only the original /0-/4 and /6 forms here. INVLPG (/7) is handled
  // separately as a 486 instruction.
  switch (Form) {
  case X86II::MRM0m:
  case X86II::MRM1m:
  case X86II::MRM2m:
  case X86II::MRM3m:
  case X86II::MRM4r:
  case X86II::MRM4m:
  case X86II::MRM6r:
  case X86II::MRM6m:
    return true;
  default:
    return false;
  }
}

inline bool isX86IA16TwoByte386Opcode(unsigned BaseOpcode) {
  if (BaseOpcode >= 0x80 && BaseOpcode <= 0x9f)
    return true; // near Jcc and SETcc

  if (BaseOpcode >= 0xb2 && BaseOpcode <= 0xb7)
    return true; // LSS/LFS/LGS and MOVZX

  if (BaseOpcode >= 0xba && BaseOpcode <= 0xbf)
    return true; // bit-test/scan and MOVSX

  switch (BaseOpcode) {
  case 0x20:
  case 0x21:
  case 0x22:
  case 0x23:
  case 0x24:
  case 0x26: // control, debug, and historical test-register moves
  case 0xa0:
  case 0xa1:
  case 0xa3:
  case 0xa4:
  case 0xa5:
  case 0xa8:
  case 0xa9:
  case 0xab:
  case 0xac:
  case 0xad:
  case 0xaf:
    return true;
  default:
    return false;
  }
}

inline X86IA16CPUFloor getX86IA16CPUFloor(const MCInst &Inst,
                                          const MCInstrInfo &MII) {
  const unsigned Opcode = Inst.getOpcode();
  const uint64_t TSFlags = MII.get(Opcode).TSFlags;
  const unsigned Form = TSFlags & X86II::FormMask;
  const unsigned OpMap = TSFlags & X86II::OpMapMask;
  const unsigned BaseOpcode = X86II::getBaseOpcodeFor(TSFlags);
  const bool Uses32BitState =
      (TSFlags & X86II::OpSizeMask) == X86II::OpSize32 ||
      (TSFlags & X86II::AdSizeMask) == X86II::AdSize32;

  // No processor through the 486 has an opcode-extension prefix (66/F2/F3 as
  // part of the opcode) or an opcode map beyond the one-byte and 0F maps.
  // Reject these encodings before the generic 32-bit operand rule; otherwise
  // unpredicated CET, PadLock, and other modern instructions can masquerade as
  // ordinary 386 forms.
  if ((TSFlags & X86II::OpPrefixMask) != 0 ||
      (OpMap != X86II::OB && OpMap != X86II::TB))
    return X86IA16CPUFloor::Post80486;

  // The register classes shared with modern X86 contain architectural holes
  // and 64-bit-only register numbers. IA-16 can access CR0/CR2/CR3 and DR0-DR7
  // on a 386 or 486. DR4 and DR5 retain their historical aliases. CR4 first
  // appeared with the Pentium, while all other listed CR/DR numbers are not
  // defined for the supported IA-16 CPU range.
  for (unsigned I = 0; I != Inst.getNumOperands(); ++I) {
    const MCOperand &Operand = Inst.getOperand(I);
    if (!Operand.isReg())
      continue;
    const MCRegister Reg = Operand.getReg();

    if (X86MCRegisterClasses[X86::CONTROL_REGRegClassID].contains(Reg)) {
      switch (Reg.id()) {
      case X86::CR0:
      case X86::CR2:
      case X86::CR3:
        break;
      case X86::CR4:
        return X86IA16CPUFloor::Post80486;
      default:
        return X86IA16CPUFloor::InvalidSpecialRegister;
      }
    }

    if (X86MCRegisterClasses[X86::DEBUG_REGRegClassID].contains(Reg)) {
      switch (Reg.id()) {
      case X86::DR0:
      case X86::DR1:
      case X86::DR2:
      case X86::DR3:
      case X86::DR4:
      case X86::DR5:
      case X86::DR6:
      case X86::DR7:
        break;
      default:
        return X86IA16CPUFloor::InvalidSpecialRegister;
      }
    }
  }

  // The 486 extended the 0F map with cache and page invalidation plus atomic
  // read-modify-write and byte-swap instructions. Check these before the
  // 386 allowlist because BSWAP32 also selects 32-bit operand state.
  if (Opcode == X86::INVLPG)
    return X86IA16CPUFloor::I80486;
  if (OpMap == X86II::TB &&
      (BaseOpcode == 0x08 || BaseOpcode == 0x09 ||
       BaseOpcode == 0xb0 || BaseOpcode == 0xb1 ||
       BaseOpcode == 0xc0 || BaseOpcode == 0xc1 ||
       (BaseOpcode >= 0xc8 && BaseOpcode <= 0xcf)))
    return X86IA16CPUFloor::I80486;

  if (OpMap == X86II::TB) {
    if (isX86IA16TwoByte286Opcode(BaseOpcode, Form))
      return Uses32BitState ? X86IA16CPUFloor::I80386
                            : X86IA16CPUFloor::I80286;

    if (isX86IA16TwoByte386Opcode(BaseOpcode))
      return X86IA16CPUFloor::I80386;

    // The historical target has an explicit ceiling. Do not infer "386" from
    // the mere presence of a 0F escape: the same map contains hundreds of
    // later, sometimes deliberately unpredicated, instructions. Named UD1 and
    // UD2 forms are also above the ceiling; users who need an intentional
    // historical invalid opcode can still emit the raw bytes explicitly.
    return X86IA16CPUFloor::Post80486;
  }

  // For the original one-byte map, selecting 32-bit operand or address state
  // is itself the 386 generation boundary.
  if (Uses32BitState)
    return X86IA16CPUFloor::I80386;

  // String port I/O uses RawFrmSrc/RawFrmDst. Those formats do not reliably
  // expose the ordinary one-byte opcode-map classification through TSFlags, so
  // classify the byte and word forms by their final MC opcode. Their dword
  // forms have already been classified as 80386 by the operand-size check.
  switch (Opcode) {
  case X86::INSB:
  case X86::INSW:
  case X86::OUTSB:
  case X86::OUTSW:
    return X86IA16CPUFloor::I80186;
  default:
    break;
  }

  if (OpMap == X86II::OB) {
    // 386 FS/GS override prefixes can be represented as their own MCInst.
    if (BaseOpcode == 0x64 || BaseOpcode == 0x65)
      return X86IA16CPUFloor::I80386;

    // ARPL is the one-byte 286 boundary.
    if (BaseOpcode == 0x63)
      return X86IA16CPUFloor::I80286;

    // The arbitrary-count shift encodings are 186+. An immediate count of
    // one is rewritten to the 8086 D0/D1 form before emission.
    if (BaseOpcode == 0xc0 || BaseOpcode == 0xc1) {
      for (unsigned I = 0; I != Inst.getNumOperands(); ++I)
        if (Inst.getOperand(I).isImm() && Inst.getOperand(I).getImm() != 1)
          return X86IA16CPUFloor::I80186;
    }

    if ((BaseOpcode >= 0x60 && BaseOpcode <= 0x62) ||
        (BaseOpcode >= 0x68 && BaseOpcode <= 0x6f) ||
        BaseOpcode == 0xc8 || BaseOpcode == 0xc9)
      return X86IA16CPUFloor::I80186;
  }

  // Some register operands encode a generation boundary that is not visible
  // in the base opcode (notably FS/GS memory overrides).
  for (unsigned I = 0; I != Inst.getNumOperands(); ++I) {
    const MCOperand &MO = Inst.getOperand(I);
    if (!MO.isReg())
      continue;
    MCRegister Reg = MO.getReg();
    if (Reg == X86::FS || Reg == X86::GS)
      return X86IA16CPUFloor::I80386;
  }

  return X86IA16CPUFloor::Baseline8086;
}

inline bool isX86IA16CPUFloorAvailable(X86IA16CPUFloor Floor,
                                       const MCSubtargetInfo &STI) {
  switch (Floor) {
  case X86IA16CPUFloor::Baseline8086:
    return true;
  case X86IA16CPUFloor::I80186:
    return STI.hasFeature(X86::Feature186);
  case X86IA16CPUFloor::I80286:
    return STI.hasFeature(X86::Feature286);
  case X86IA16CPUFloor::I80386:
    return STI.hasFeature(X86::Feature386);
  case X86IA16CPUFloor::I80486:
    // IA-16 currently exposes 80486 as its highest historical CPU. The shared
    // X86 target tables spell that processor i486, so normalize the frontend
    // alias before enforcing this otherwise featureless generation boundary.
    return X86::canonicalizeIA16CPUName(STI.getCPU()) == "i486";
  case X86IA16CPUFloor::Post80486:
  case X86IA16CPUFloor::InvalidSpecialRegister:
    return false;
  }
  llvm_unreachable("unknown IA-16 CPU floor");
}

inline StringRef getX86IA16CPUFloorName(X86IA16CPUFloor Floor) {
  switch (Floor) {
  case X86IA16CPUFloor::Baseline8086:
    return "8086 or later";
  case X86IA16CPUFloor::I80186:
    return "80186 or later";
  case X86IA16CPUFloor::I80286:
    return "80286 or later";
  case X86IA16CPUFloor::I80386:
    return "80386 or later";
  case X86IA16CPUFloor::I80486:
    return "80486 or later";
  case X86IA16CPUFloor::Post80486:
    return "a processor newer than 80486";
  case X86IA16CPUFloor::InvalidSpecialRegister:
    return "a defined IA-16 control or debug register";
  }
  llvm_unreachable("unknown IA-16 CPU floor");
}

} // namespace llvm

#endif
