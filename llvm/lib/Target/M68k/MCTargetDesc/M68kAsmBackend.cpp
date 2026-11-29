//===-- M68kAsmBackend.cpp - M68k Assembler Backend -------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// This file contains definitions for M68k assembler backend.
///
//===----------------------------------------------------------------------===//

#include "MCTargetDesc/M68kBaseInfo.h"
#include "MCTargetDesc/M68kFixupKinds.h"

#include "llvm/BinaryFormat/ELF.h"
#include "llvm/BinaryFormat/MachO.h"
#include "llvm/MC/MCAsmBackend.h"
#include "llvm/MC/MCAssembler.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCELFObjectWriter.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/MCMachObjectWriter.h"
#include "llvm/MC/MCObjectWriter.h"
#include "llvm/MC/MCRegisterInfo.h"
#include "llvm/MC/MCSectionCOFF.h"
#include "llvm/MC/MCSectionELF.h"
#include "llvm/MC/MCSectionMachO.h"
#include "llvm/MC/MCSubtargetInfo.h"
#include "llvm/MC/MCValue.h"
#include "llvm/MC/TargetRegistry.h"
#include "llvm/Support/Debug.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/Support/MathExtras.h"
#include "llvm/Support/raw_ostream.h"

using namespace llvm;

#define DEBUG_TYPE "M68k-asm-backend"

namespace {

class M68kAsmBackend : public MCAsmBackend {
  bool Allows32BitBranch;
  bool HasLongBranchExtensionSentinel;

public:
  M68kAsmBackend(const Target &T, const MCSubtargetInfo &STI)
      : MCAsmBackend(llvm::endianness::big),
        Allows32BitBranch(STI.hasFeature(M68k::FeatureISA20)),
        HasLongBranchExtensionSentinel(STI.hasFeature(M68k::FeatureISA20)) {}

  MCFixupKindInfo getFixupKindInfo(MCFixupKind Kind) const override;

  std::optional<bool> evaluateFixup(const MCFragment &, MCFixup &Fixup,
                                    MCValue &Target,
                                    uint64_t &Value) override;

  void applyFixup(const MCFragment &, const MCFixup &, const MCValue &,
                  uint8_t *Data, uint64_t Value, bool IsResolved) override;

  bool mayNeedRelaxation(unsigned Opcode, ArrayRef<MCOperand> Operands,
                         const MCSubtargetInfo &STI) const override;

  bool fixupNeedsRelaxationAdvanced(const MCFragment &, const MCFixup &,
                                    const MCValue &, uint64_t,
                                    bool) const override;

  void relaxInstruction(MCInst &Inst,
                        const MCSubtargetInfo &STI) const override;

  /// Returns the minimum size of a nop in bytes on this target. The assembler
  /// will use this to emit excess padding in situations where the padding
  /// required for simple alignment would be less than the minimum nop size.
  unsigned getMinimumNopSize() const override { return 2; }

  /// Write a sequence of optimal nops to the output, covering \p Count bytes.
  /// \return - true on success, false on failure
  bool writeNopData(raw_ostream &OS, uint64_t Count,
                    const MCSubtargetInfo *STI) const override;
};
} // end anonymous namespace

MCFixupKindInfo M68kAsmBackend::getFixupKindInfo(MCFixupKind Kind) const {
  static const MCFixupKindInfo Infos[M68k::NumTargetFixupKinds] = {
      {"fixup_M68k_Branch8", 0, 8, 0},
      {"fixup_M68k_PCIndexDisp8", 0, 8, 0},
      {"fixup_M68k_SunPCIBD16", 0, 16, 0},
      {"fixup_M68k_SunPCIBD32", 0, 32, 0},
      {"fixup_M68k_Immediate8", 0, 8, 0},
      {"fixup_M68k_Immediate16", 0, 16, 0},
      {"fixup_M68k_Immediate32", 0, 32, 0},
  };

  if (Kind < FirstTargetFixupKind)
    return MCAsmBackend::getFixupKindInfo(Kind);
  assert(unsigned(Kind - FirstTargetFixupKind) < M68k::NumTargetFixupKinds &&
         "Invalid M68k fixup kind");
  return Infos[Kind - FirstTargetFixupKind];
}

std::optional<bool>
M68kAsmBackend::evaluateFixup(const MCFragment &, MCFixup &Fixup,
                              MCValue &Target, uint64_t &Value) {
  if (Fixup.getKind() != M68k::fixup_M68k_PCIndexDisp8 ||
      !Target.isAbsolute())
    return std::nullopt;

  // The expression is a literal displacement. Do not apply MCAssembler's
  // ordinary PC-relative subtraction of the fixup field address.
  Value = static_cast<uint64_t>(Target.getConstant());
  return true;
}

void M68kAsmBackend::applyFixup(const MCFragment &F, const MCFixup &Fixup,
                                const MCValue &Target, uint8_t *Data,
                                uint64_t Value, bool IsResolved) {
  if (!IsResolved)
    Asm->getWriter().recordRelocation(F, Fixup, Target, Value);

  // The object writer may reject this fixup. Do not apply an unsupported
  // kind after its diagnostic, especially in assertion-enabled builds.
  if (Asm->getContext().hadError())
    return;

  unsigned Size = 1 << getFixupKindLog2Size(Fixup.getKind());
  assert(Fixup.getOffset() + Size <= F.getSize() && "Invalid fixup offset!");
  if (IsResolved && Fixup.getKind() == M68k::fixup_M68k_Branch8) {
    int64_t Displacement = static_cast<int64_t>(Value);
    if (!isInt<8>(Displacement)) {
      Asm->getContext().reportError(Fixup.getLoc(),
                                    "PC-relative displacement out of range");
      return;
    }
    if (Displacement == 0) {
      Asm->getContext().reportError(
          Fixup.getLoc(),
          "short branch displacement uses the zero extension sentinel");
      return;
    }
    if (HasLongBranchExtensionSentinel && Displacement == -1) {
      Asm->getContext().reportError(
          Fixup.getLoc(),
          "short branch displacement uses the long extension sentinel");
      return;
    }
  }
  // Brief indexed addresses and word branch displacements are signed. They
  // cannot use the unsigned overflow allowance of ordinary data fixups: DBcc
  // has no longer encoding to relax to, so truncation would branch elsewhere.
  if (IsResolved && Fixup.isPCRel() && Size < 4 &&
      !isIntN(Size * 8, static_cast<int64_t>(Value))) {
    Asm->getContext().reportError(Fixup.getLoc(),
                                  "PC-relative displacement out of range");
    return;
  }
  // For formats that store relocation addends in the field, the object writer
  // may adjust Value even when the symbol remains unresolved. Check the final
  // field for these explicit-width Sun fixups in either case. RELA writers
  // leave the addend in the relocation and clear Value, so those relocations
  // remain deferred.
  if ((Fixup.getKind() == M68k::fixup_M68k_SunPCIBD16 ||
       Fixup.getKind() == M68k::fixup_M68k_SunPCIBD32) &&
      !isIntN(Size * 8, static_cast<int64_t>(Value)) &&
      !isUIntN(Size * 8, Value)) {
    Asm->getContext().reportError(
        Fixup.getLoc(), "Sun PC base displacement out of range");
    return;
  }
  if (IsResolved &&
      (Fixup.getKind() == M68k::fixup_M68k_Immediate8 ||
       Fixup.getKind() == M68k::fixup_M68k_Immediate16 ||
       Fixup.getKind() == M68k::fixup_M68k_Immediate32) &&
      !isIntN(Size * 8, static_cast<int64_t>(Value)) &&
      !isUIntN(Size * 8, Value)) {
    Asm->getContext().reportError(Fixup.getLoc(),
                                  "immediate operand out of range");
    return;
  }
  // Check that uppper bits are either all zeros or all ones.
  // Specifically ignore overflow/underflow as long as the leakage is
  // limited to the lower bits. This is to remain compatible with
  // other assemblers.
  assert(isIntN(Size * 8 + 1, static_cast<int64_t>(Value)) &&
         "Value does not fit in the Fixup field");

  // Write in Big Endian
  for (unsigned i = 0; i != Size; ++i)
    Data[i] = uint8_t(static_cast<int64_t>(Value) >> ((Size - i - 1) * 8));
}

/// cc—Carry clear      GE—Greater than or equal
/// LS—Lower or same    PL—Plus
/// CS—Carry set        GT—Greater than
/// LT—Less than
/// EQ—Equal            HI—Higher
/// MI—Minus            VC—Overflow clear
///                     LE—Less than or equal
/// NE—Not equal        VS—Overflow set
static unsigned getRelaxedOpcodeBranch(unsigned Op) {
  switch (Op) {
  default:
    return Op;

  // 8 -> 16
  case M68k::BRA8:
    return M68k::BRA16;
  case M68k::BSR8:
    return M68k::BSR16;
  case M68k::Bcc8:
    return M68k::Bcc16;
  case M68k::Bls8:
    return M68k::Bls16;
  case M68k::Blt8:
    return M68k::Blt16;
  case M68k::Beq8:
    return M68k::Beq16;
  case M68k::Bmi8:
    return M68k::Bmi16;
  case M68k::Bne8:
    return M68k::Bne16;
  case M68k::Bge8:
    return M68k::Bge16;
  case M68k::Bcs8:
    return M68k::Bcs16;
  case M68k::Bpl8:
    return M68k::Bpl16;
  case M68k::Bgt8:
    return M68k::Bgt16;
  case M68k::Bhi8:
    return M68k::Bhi16;
  case M68k::Bvc8:
    return M68k::Bvc16;
  case M68k::Ble8:
    return M68k::Ble16;
  case M68k::Bvs8:
    return M68k::Bvs16;

  // 16 -> 32
  case M68k::BRA16:
    return M68k::BRA32;
  case M68k::BSR16:
    return M68k::BSR32;
  case M68k::Bcc16:
    return M68k::Bcc32;
  case M68k::Bls16:
    return M68k::Bls32;
  case M68k::Blt16:
    return M68k::Blt32;
  case M68k::Beq16:
    return M68k::Beq32;
  case M68k::Bmi16:
    return M68k::Bmi32;
  case M68k::Bne16:
    return M68k::Bne32;
  case M68k::Bge16:
    return M68k::Bge32;
  case M68k::Bcs16:
    return M68k::Bcs32;
  case M68k::Bpl16:
    return M68k::Bpl32;
  case M68k::Bgt16:
    return M68k::Bgt32;
  case M68k::Bhi16:
    return M68k::Bhi32;
  case M68k::Bvc16:
    return M68k::Bvc32;
  case M68k::Ble16:
    return M68k::Ble32;
  case M68k::Bvs16:
    return M68k::Bvs32;
  }
}

static unsigned getRelaxedOpcode(unsigned Opcode) {
  if (Opcode == M68k::JMPGNU16)
    return M68k::JMP32b;
  if (Opcode == M68k::CALLGNU16)
    return M68k::CALLb;
  if (Opcode == M68k::CALLq)
    return M68k::CALLl;
  if (Opcode == M68k::LEA32q)
    return M68k::LEA32l;
  return getRelaxedOpcodeBranch(Opcode);
}

static bool hasWordPCRelativeDisp(unsigned Opcode) {
  switch (Opcode) {
  case M68k::CALLq:
  case M68k::LEA32q:
  case M68k::BRA16:
  case M68k::BSR16:
  case M68k::Bcc16:
  case M68k::Bls16:
  case M68k::Blt16:
  case M68k::Beq16:
  case M68k::Bmi16:
  case M68k::Bne16:
  case M68k::Bpl16:
  case M68k::Bge16:
  case M68k::Bcs16:
  case M68k::Bgt16:
  case M68k::Bhi16:
  case M68k::Bvc16:
  case M68k::Ble16:
  case M68k::Bvs16:
    return true;
  default:
    return false;
  }
}

// Condition code for the short branch which skips the veneer. Zero denotes
// an unconditional branch. A missing entry is not a compiler branch.
static int oldCPUFarBranchCondition(unsigned Opcode) {
  switch (Opcode) {
  default:
    return -1;
  case M68k::BRA16:
    return 0;
  case M68k::Bhi16:
    return 3;
  case M68k::Bls16:
    return 2;
  case M68k::Bcc16:
    return 5;
  case M68k::Bcs16:
    return 4;
  case M68k::Bne16:
    return 7;
  case M68k::Beq16:
    return 6;
  case M68k::Bvc16:
    return 9;
  case M68k::Bvs16:
    return 8;
  case M68k::Bpl16:
    return 11;
  case M68k::Bmi16:
    return 10;
  case M68k::Bge16:
    return 13;
  case M68k::Blt16:
    return 12;
  case M68k::Bgt16:
    return 15;
  case M68k::Ble16:
    return 14;
  }
}

bool M68kAsmBackend::mayNeedRelaxation(unsigned Opcode, ArrayRef<MCOperand> Ops,
                                       const MCSubtargetInfo &STI) const {
  if (Opcode == M68k::JMPGNU16 || Opcode == M68k::CALLGNU16)
    return true;
  // M68000/M68010 have no long PC-relative encoding. Keep unresolved
  // references at the largest supported width; resolved overflow is diagnosed
  // when applying the word fixup.
  if (!Allows32BitBranch && hasWordPCRelativeDisp(Opcode))
    return Ops.size() == 2 && Ops[1].isImm() &&
           Ops[1].getImm() == M68k::FarBranchRelaxMarker &&
           oldCPUFarBranchCondition(Opcode) >= 0;
  // Branches, calls, and address calculations can grow on later CPUs.
  return getRelaxedOpcode(Opcode) != Opcode;
}

bool M68kAsmBackend::fixupNeedsRelaxationAdvanced(const MCFragment &,
                                                  const MCFixup &Fixup,
                                                  const MCValue &,
                                                  uint64_t UnsignedValue,
                                                  bool Resolved) const {
  // Explicit .s/.b branch opcodes are intentionally not relaxable. Their
  // dedicated fixup diagnoses overflow and CPU-specific sentinels when the
  // resolved value is applied.
  if (Fixup.getKind() == M68k::fixup_M68k_Branch8)
    return false;
  if (!Resolved)
    return true;
  int64_t Value = static_cast<int64_t>(UnsignedValue);

  if (!isInt<32>(Value)) {
    Asm->getContext().reportError(Fixup.getLoc(),
                                 "PC-relative displacement out of range");
    return false;
  }

  // Relax if the value is too big for a (signed) i8
  // (or signed i16 if 32 bit branches can be used). This means
  // that byte-wide instructions have to matched by default
  unsigned KindLog2Size = getFixupKindLog2Size(Fixup.getKind());
  bool FixupFieldTooSmall = false;
  if (!isInt<8>(Value) && KindLog2Size == 0)
    FixupFieldTooSmall = true;
  else if (!isInt<16>(Value) && KindLog2Size <= 1)
    FixupFieldTooSmall = true;

  // NOTE
  // A branch to the immediately following instruction automatically
  // uses the 16-bit displacement format because the 8-bit
  // displacement field contains $00 (zero offset).
  bool ZeroDisplacementNeedsFixup = Value == 0 && KindLog2Size == 0;

  return ZeroDisplacementNeedsFixup || FixupFieldTooSmall;
}

// NOTE Can tblgen help at all here to verify there aren't other instructions
// we can relax?
void M68kAsmBackend::relaxInstruction(MCInst &Inst,
                                      const MCSubtargetInfo &STI) const {
  int Cond = oldCPUFarBranchCondition(Inst.getOpcode());
  if (!Allows32BitBranch && Cond >= 0 && Inst.getNumOperands() == 2 &&
      Inst.getOperand(1).isImm() &&
      Inst.getOperand(1).getImm() == M68k::FarBranchRelaxMarker) {
    Inst.setOpcode(M68k::FARBRANCH);
    Inst.getOperand(1) = MCOperand::createImm(Cond);
    return;
  }
  unsigned RelaxedOp = getRelaxedOpcode(Inst.getOpcode());
  assert(RelaxedOp != Inst.getOpcode());
  if (Inst.getOpcode() == M68k::CALLq || Inst.getOpcode() == M68k::LEA32q) {
    // The full PC-relative form has a suppressed index and a unit scale.
    Inst.addOperand(MCOperand::createReg(0));
    Inst.addOperand(MCOperand::createImm(1));
  }
  Inst.setOpcode(RelaxedOp);
}

bool M68kAsmBackend::writeNopData(raw_ostream &OS, uint64_t Count,
                                  const MCSubtargetInfo *STI) const {
  // Cannot emit NOP with size being not multiple of 16 bits.
  if (Count % 2 != 0)
    return false;

  uint64_t NumNops = Count / 2;
  for (uint64_t i = 0; i != NumNops; ++i) {
    OS << "\x4E\x71";
  }

  return true;
}

namespace {

class M68kELFAsmBackend : public M68kAsmBackend {
public:
  uint8_t OSABI;
  M68kELFAsmBackend(const Target &T, const MCSubtargetInfo &STI, uint8_t OSABI)
      : M68kAsmBackend(T, STI), OSABI(OSABI) {}

  std::unique_ptr<MCObjectTargetWriter>
  createObjectTargetWriter() const override {
    return createM68kELFObjectWriter(OSABI);
  }
};

class M68kMachOAsmBackend : public M68kAsmBackend {
  std::string CPU;
  bool IsNeXTStep;

public:
  M68kMachOAsmBackend(const Target &T, const MCSubtargetInfo &STI)
      : M68kAsmBackend(T, STI), CPU(STI.getCPU().str()),
        IsNeXTStep(STI.getTargetTriple().isOSNextStep()) {}

  std::unique_ptr<MCObjectTargetWriter>
  createObjectTargetWriter() const override {
    return createM68kMachObjectWriter(CPU, IsNeXTStep);
  }
};

} // end anonymous namespace

MCAsmBackend *llvm::createM68kAsmBackend(const Target &T,
                                         const MCSubtargetInfo &STI,
                                         const MCRegisterInfo &MRI,
                                         const MCTargetOptions &Options) {
  const Triple &TheTriple = STI.getTargetTriple();
  if (TheTriple.isOSBinFormatMachO())
    return new M68kMachOAsmBackend(T, STI);
  uint8_t OSABI = MCELFObjectTargetWriter::getOSABI(TheTriple.getOS());
  return new M68kELFAsmBackend(T, STI, OSABI);
}
