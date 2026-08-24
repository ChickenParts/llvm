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
};

inline X86IA16CPUFloor getX86IA16CPUFloor(const MCInst &Inst,
                                          const MCInstrInfo &MII) {
  const unsigned Opcode = Inst.getOpcode();
  const uint64_t TSFlags = MII.get(Opcode).TSFlags;
  const unsigned OpMap = TSFlags & X86II::OpMapMask;
  const unsigned BaseOpcode = X86II::getBaseOpcodeFor(TSFlags);

  // The currently supported IA-16 CPU range ends at the 80486. Several later
  // system instructions have no ordinary TableGen feature predicate and would
  // otherwise be mistaken for 286/386 instructions solely from their 0F-map
  // opcode. Reject them explicitly until the frontend exposes a later CPU.
  switch (Opcode) {
  case X86::CPUID:
  case X86::RDTSC:
  case X86::RDPMC:
  case X86::RDMSR:
  case X86::WRMSR:
  case X86::SYSENTER:
  case X86::SYSEXIT:
  case X86::SYSCALL:
  case X86::SYSRET:
  case X86::RSM:
    return X86IA16CPUFloor::Post80486;
  default:
    break;
  }

  // The 486 extended the 0F map with cache and page invalidation plus atomic
  // read-modify-write and byte-swap instructions. Check these before the
  // operand-size rule because BSWAP32 otherwise looks like an ordinary 386
  // instruction merely because it selects a 32-bit operand.
  if (Opcode == X86::INVLPG)
    return X86IA16CPUFloor::I80486;
  if (OpMap == X86II::TB &&
      (BaseOpcode == 0x08 || BaseOpcode == 0x09 ||
       BaseOpcode == 0xb0 || BaseOpcode == 0xb1 ||
       BaseOpcode == 0xc0 || BaseOpcode == 0xc1 ||
       (BaseOpcode >= 0xc8 && BaseOpcode <= 0xcf)))
    return X86IA16CPUFloor::I80486;

  // CR4 was introduced with the 486. Its MOV encodings use ordinary 32-bit
  // operands and would otherwise be accepted by the generic 386 operand-size
  // rule below. Check the register itself before classifying all 32-bit forms.
  for (unsigned I = 0; I != Inst.getNumOperands(); ++I)
    if (Inst.getOperand(I).isReg() && Inst.getOperand(I).getReg() == X86::CR4)
      return X86IA16CPUFloor::I80486;

  // Operand- and address-size overrides selecting 32-bit state require a 386,
  // regardless of the mnemonic's other properties. Keep this before family
  // checks so INSL/OUTSL cannot be mistaken for their 80186 byte/word forms.
  if ((TSFlags & X86II::OpSizeMask) == X86II::OpSize32 ||
      (TSFlags & X86II::AdSizeMask) == X86II::AdSize32)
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

  if (OpMap == X86II::TB) {
    // 0F 00 through 0F 06 are the 286 protected-mode family. The remaining
    // two-byte map was introduced by the 386 or later. The 486 and later
    // additions have already been separated above.
    if (BaseOpcode <= 0x06)
      return X86IA16CPUFloor::I80286;
    return X86IA16CPUFloor::I80386;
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
    if (Reg == X86::FS || Reg == X86::GS ||
        X86MCRegisterClasses[X86::DEBUG_REGRegClassID].contains(Reg) ||
        X86MCRegisterClasses[X86::CONTROL_REGRegClassID].contains(Reg))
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
  }
  llvm_unreachable("unknown IA-16 CPU floor");
}

} // namespace llvm

#endif
