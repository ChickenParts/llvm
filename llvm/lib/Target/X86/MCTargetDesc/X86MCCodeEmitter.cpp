//===- X86MCCodeEmitter.cpp - Validate and encode X86 instructions -------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Keep the generated X86 encoder implementation isolated from the IA-16 CPU
// floor and segmented-ELF policies. The wrapper validates the final MCInst,
// after instruction selection, pseudo expansion, assembler matching, and
// encoding optimization, so direct assembly and compiler-generated code share
// one fail-closed implementation.
//
//===----------------------------------------------------------------------===//

#define createX86MCCodeEmitter createX86MCCodeEmitterImpl
#include "X86MCCodeEmitter.inc"
#undef createX86MCCodeEmitter

#include "MCTargetDesc/X86IA16CPUFloor.h"
#include "MCTargetDesc/X86MCAsmInfo.h"
#include "llvm/ADT/SmallString.h"
#include "llvm/ADT/Twine.h"
#include "llvm/BinaryFormat/ELF.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/MC/MCFixup.h"
#include "llvm/MC/MCSymbol.h"
#include "llvm/MC/MCValue.h"
#include "llvm/Support/MathExtras.h"
#include "llvm/TargetParser/Triple.h"
#include <memory>
#include <utility>

namespace llvm {
MCCodeEmitter *createX86MCCodeEmitter(const MCInstrInfo &MCII,
                                      MCContext &Ctx);
} // namespace llvm

namespace {

// Keep the validating wrapper in the generated encoder's inheritance chain.
// X86AsmBackend uses X86_MC::emitPrefix while laying out padding; that helper
// receives only an MCCodeEmitter reference and forwards to the X86 encoder.
// Deriving from X86MCCodeEmitter makes that existing forwarding cast valid for
// the wrapped encoder as well as for the generated encoder itself.
class X86IA16ValidatingCodeEmitter final : public X86MCCodeEmitter {
  const MCInstrInfo &MCII;
  MCContext &Ctx;

  void encodeIA16FarCall(const MCInst &Inst, SmallVectorImpl<char> &CB,
                         SmallVectorImpl<MCFixup> &Fixups,
                         const MCSubtargetInfo &STI) const;

public:
  X86IA16ValidatingCodeEmitter(const MCInstrInfo &MCII, MCContext &Ctx)
      : X86MCCodeEmitter(MCII, Ctx), MCII(MCII), Ctx(Ctx) {}

  void reset() override { X86MCCodeEmitter::reset(); }

  void encodeInstruction(const MCInst &Inst, SmallVectorImpl<char> &CB,
                         SmallVectorImpl<MCFixup> &Fixups,
                         const MCSubtargetInfo &STI) const override {
    if (Inst.getOpcode() == X86::JCC_8086) {
      assert(STI.hasFeature(X86::Is16Bit) &&
             !STI.hasFeature(X86::Feature386) &&
             "8086 branch expansion selected for another CPU");
      // J!cc +3; JMP rel16. Keep the JMP fixup relative to its own end, but
      // relocate its field offset past the two-byte conditional skip.
      CB.push_back(0x70 | (Inst.getOperand(1).getImm() ^ 1));
      CB.push_back(3);
      MCInst Jump;
      Jump.setOpcode(X86::JMP_2);
      Jump.setLoc(Inst.getLoc());
      Jump.addOperand(Inst.getOperand(0));
      SmallVector<char, 3> JumpBytes;
      SmallVector<MCFixup, 1> JumpFixups;
      X86MCCodeEmitter::encodeInstruction(Jump, JumpBytes, JumpFixups, STI);
      CB.append(JumpBytes);
      for (MCFixup Fixup : JumpFixups) {
        Fixup.setOffset(Fixup.getOffset() + 2);
        Fixups.push_back(Fixup);
      }
      return;
    }
    if (Ctx.getTargetTriple().getArch() == Triple::ia16) {
      X86IA16CPUFloor Floor = getX86IA16CPUFloor(Inst, MCII);
      if (!isX86IA16CPUFloorAvailable(Floor, STI)) {
        Ctx.reportError(Inst.getLoc(),
                        Twine("instruction requires: ") +
                            getX86IA16CPUFloorName(Floor));
        return;
      }

      if (Ctx.getTargetTriple().getArch() == Triple::ia16 &&
          Inst.getOpcode() == X86::FARCALL16i &&
          Inst.getNumOperands() >= 2 && Inst.getOperand(0).isExpr()) {
        const MCOperand &Segment = Inst.getOperand(1);
        bool NeedsSegmentRelocs = Segment.isImm() && Segment.getImm() == 0;
        if (Segment.isExpr()) {
          MCValue SegmentValue;
          NeedsSegmentRelocs =
              Segment.getExpr()->evaluateAsRelocatable(SegmentValue, nullptr) &&
              SegmentValue.getSpecifier() == X86::S_SEG16;
        }
        if (NeedsSegmentRelocs && Ctx.getTargetTriple().isOSBinFormatELF()) {
          encodeIA16FarCall(Inst, CB, Fixups, STI);
          return;
        }
      }
    }

    const size_t StartByte = CB.size();
    const size_t FirstFixup = Fixups.size();
    X86MCCodeEmitter::encodeInstruction(Inst, CB, Fixups, STI);
    if (Ctx.getTargetTriple().getArch() != Triple::ia16 ||
        !Ctx.getTargetTriple().isOSBinFormatELF())
      return;

    // A far address's low word is symbol - symbol!. GNU IA-16 represents
    // this difference as an ordered pair of relocations on one REL field.
    // Do this before MC attempts to resolve the cross-section subtraction.
    for (size_t I = FirstFixup; I != Fixups.size(); ++I) {
      const MCFixup Fixup = Fixups[I];
      MCValue Value;
      if (Fixup.getKind() != FK_Data_2 || Fixup.isPCRel() ||
          !Fixup.getValue()->evaluateAsRelocatable(Value, nullptr) ||
          !Value.getAddSym() || !Value.getSubSym() ||
          Value.getSpecifier() != X86::S_None)
        continue;
      SmallString<128> SegmentName(Value.getAddSym()->getName());
      if (SegmentName.empty())
        continue;
      if (SegmentName.back() == '&')
        SegmentName.back() = '!';
      else if (SegmentName.back() != '!')
        SegmentName.push_back('!');
      if (Value.getSubSym()->getName() != SegmentName)
        continue;

      const uint32_t Offset = Fixup.getOffset();
      const uint16_t Addend = Value.getConstant();
      CB[StartByte + Offset] = char(Addend);
      CB[StartByte + Offset + 1] = char(Addend >> 8);
      Fixups[I] = MCFixup::create(
          Offset, MCSymbolRefExpr::create(Value.getAddSym(), Ctx),
          static_cast<MCFixupKind>(FirstLiteralRelocationKind + ELF::R_386_16),
          /*PCRel=*/false);
      Fixups.insert(
          Fixups.begin() + ++I,
          MCFixup::create(
              Offset, MCSymbolRefExpr::create(Value.getSubSym(), Ctx),
              static_cast<MCFixupKind>(FirstLiteralRelocationKind +
                                       ELF::R_386_SUB16),
              /*PCRel=*/false));
    }
  }
};

void X86IA16ValidatingCodeEmitter::encodeIA16FarCall(
    const MCInst &Inst, SmallVectorImpl<char> &CB,
    SmallVectorImpl<MCFixup> &Fixups, const MCSubtargetInfo &STI) const {
  MCValue Target;
  if (!Inst.getOperand(0).getExpr()->evaluateAsRelocatable(Target, nullptr) ||
      !Target.getAddSym() || Target.getSubSym() ||
      Target.getSpecifier() != X86::S_None) {
    Ctx.reportError(
        Inst.getLoc(),
        "unsupported IA-16 direct far-call offset expression");
    return;
  }

  const int64_t Addend = Target.getConstant();
  if (!isInt<16>(Addend) &&
      !(Addend >= 0 && isUInt<16>(static_cast<uint64_t>(Addend)))) {
    Ctx.reportError(Inst.getLoc(),
                    "IA-16 direct far-call addend does not fit 16 bits");
    return;
  }

  const MCSymbol *TargetSym = Target.getAddSym();
  if (TargetSym->getName().empty()) {
    Ctx.reportError(Inst.getLoc(),
                    "IA-16 direct far-call target has no symbol name");
    return;
  }

  SmallString<128> AuxName(TargetSym->getName());
  if (AuxName.back() == '&')
    AuxName.back() = '!';
  else if (AuxName.back() != '!')
    AuxName.push_back('!');
  MCSymbol *AuxSym = Ctx.getOrCreateSymbol(AuxName);

  const MCOperand &SegmentOp = Inst.getOperand(1);
  if (SegmentOp.isImm()) {
    if (SegmentOp.getImm() != 0) {
      Ctx.reportError(
          Inst.getLoc(),
          "FARCALL16i segment placeholder must be zero before relocation");
      return;
    }
  } else if (SegmentOp.isExpr()) {
    MCValue Segment;
    if (!SegmentOp.getExpr()->evaluateAsRelocatable(Segment, nullptr) ||
        Segment.getAddSym() != AuxSym || Segment.getSubSym() ||
        Segment.getConstant() != 0 ||
        Segment.getSpecifier() != X86::S_SEG16) {
      Ctx.reportError(
          Inst.getLoc(),
          "FARCALL16i segment must be the matching symbol!@SEG16 auxiliary");
      return;
    }
  } else {
    Ctx.reportError(
        Inst.getLoc(),
        "FARCALL16i segment must be a zero placeholder or SEG16 expression");
    return;
  }

  const MCExpr *TargetExpr =
      MCSymbolRefExpr::create(TargetSym, Ctx, Inst.getLoc());
  const MCExpr *AuxExpr =
      MCSymbolRefExpr::create(AuxSym, Ctx, Inst.getLoc());
  const MCExpr *SegmentExpr =
      MCSymbolRefExpr::create(AuxSym, X86::S_SEG16, Ctx, Inst.getLoc());

  // GNU IA-16 uses REL records. Put the ordinary symbol addend in the offset
  // bytes, then force the ordered relocation chain:
  //
  //   R_386_16 target
  //   R_386_SUB16 target!
  //   R_386_SEG16 target!
  //
  // The generated encoder supplies the final SEG16 fixup; the two literal
  // relocations below preserve the preceding same-offset order and cannot be
  // folded away for a local target.
  MCInst Encoded = Inst;
  Encoded.getOperand(0) = MCOperand::createImm(Addend);
  Encoded.getOperand(1) = MCOperand::createExpr(SegmentExpr);

  const size_t FirstFixup = Fixups.size();
  X86MCCodeEmitter::encodeInstruction(Encoded, CB, Fixups, STI);
  if (Fixups.size() != FirstFixup + 1) {
    Ctx.reportError(
        Inst.getLoc(),
        "FARCALL16i encoding did not produce exactly one segment fixup");
    return;
  }

  const MCFixup &SegmentFixup = Fixups[FirstFixup];
  MCValue SegmentTarget;
  if (SegmentFixup.getOffset() < 2 ||
      !SegmentFixup.getValue()->evaluateAsRelocatable(SegmentTarget, nullptr) ||
      SegmentTarget.getAddSym() != AuxSym || SegmentTarget.getSubSym() ||
      SegmentTarget.getConstant() != 0 ||
      SegmentTarget.getSpecifier() != X86::S_SEG16) {
    Ctx.reportError(Inst.getLoc(),
                    "FARCALL16i generated segment fixup violated the ABI");
    return;
  }

  const uint32_t OffsetFixup = SegmentFixup.getOffset() - 2;
  Fixups.insert(
      Fixups.begin() + FirstFixup,
      MCFixup::create(
          OffsetFixup, TargetExpr,
          static_cast<MCFixupKind>(FirstLiteralRelocationKind + ELF::R_386_16),
          /*PCRel=*/false));
  Fixups.insert(
      Fixups.begin() + FirstFixup + 1,
      MCFixup::create(
          OffsetFixup, AuxExpr,
          static_cast<MCFixupKind>(FirstLiteralRelocationKind +
                                   ELF::R_386_SUB16),
          /*PCRel=*/false));
}

} // end anonymous namespace

MCCodeEmitter *llvm::createX86MCCodeEmitter(const MCInstrInfo &MCII,
                                            MCContext &Ctx) {
  return new X86IA16ValidatingCodeEmitter(MCII, Ctx);
}
