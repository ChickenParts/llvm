//===-- VAXAsmBackend.cpp - VAX Assembler Backend ---------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
// VAX is little-endian with variable-length instructions. Fixups patch the
// little-endian displacement/immediate bytes in place; unresolved fixups
// become R_VAX_* relocations via VAXELFObjectWriter.
//===----------------------------------------------------------------------===//

#include "VAXFixupKinds.h"
#include "MCTargetDesc/VAXMCTargetDesc.h"
#include "llvm/MC/MCAsmBackend.h"
#include "llvm/MC/MCAssembler.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCELFObjectWriter.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/MCObjectWriter.h"
#include "llvm/MC/MCSubtargetInfo.h"
#include "llvm/MC/MCValue.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/Support/Endian.h"
#include "llvm/Support/EndianStream.h"
#include "llvm/Support/MathExtras.h"
#include "llvm/Support/raw_ostream.h"

using namespace llvm;

namespace {
class VAXAsmBackend : public MCAsmBackend {
  Triple::OSType OSType;

public:
  VAXAsmBackend(const Target &T, Triple::OSType OST)
      : MCAsmBackend(llvm::endianness::little), OSType(OST) {}

  void applyFixup(const MCFragment &, const MCFixup &, const MCValue &Target,
                  uint8_t *Data, uint64_t Value, bool IsResolved) override;

  std::unique_ptr<MCObjectTargetWriter>
  createObjectTargetWriter() const override;

  MCFixupKindInfo getFixupKindInfo(MCFixupKind Kind) const override;

  bool writeNopData(raw_ostream &OS, uint64_t Count,
                    const MCSubtargetInfo *STI) const override;
  bool mayNeedRelaxation(unsigned Opcode, ArrayRef<MCOperand> Operands,
                         const MCSubtargetInfo &STI) const override {
    return false;
  }
};

bool VAXAsmBackend::writeNopData(raw_ostream &OS, uint64_t Count,
                                 const MCSubtargetInfo *STI) const {
  // VAX NOP is single byte 0x01.
  for (uint64_t i = 0; i < Count; ++i)
    OS.write(0x01);
  return true;
}

void VAXAsmBackend::applyFixup(const MCFragment &F, const MCFixup &Fixup,
                               const MCValue &Target, uint8_t *Data,
                               uint64_t Value, bool IsResolved) {
  MCFixupKind Kind = Fixup.getKind();
  unsigned NumBytes = (getFixupKindInfo(Kind).TargetSize + 7) / 8;
  // VAX PC-relative instruction relocations are defined from the byte after
  // the displacement field. MC's local fixup calculation is based at the
  // field start, so adjust only fully resolved fixups here. Unresolved RELA
  // relocations retain an unmodified symbol addend; the linker applies the
  // architecture's field-end bias when it relocates them.
  if (IsResolved && Fixup.isPCRel() &&
      (Kind == VAX::FIXUP_VAX_PC8 || Kind == VAX::FIXUP_VAX_PC16 ||
       Kind == VAX::FIXUP_VAX_PC32 || Kind == VAX::FIXUP_VAX_GOT32 ||
       Kind == VAX::FIXUP_VAX_PLT32)) {
    int64_t Displacement = int64_t(Value) - NumBytes;
    if ((Kind == VAX::FIXUP_VAX_PC8 && !isInt<8>(Displacement)) ||
        (Kind == VAX::FIXUP_VAX_PC16 && !isInt<16>(Displacement))) {
      Asm->getContext().reportError(Fixup.getLoc(),
                                    "out of range pc-relative fixup value");
      return;
    }
    Value = uint64_t(Displacement);
  }
  if (!IsResolved) {
    MCValue RelocTarget = Target;
    // Generic symbol-minus-PC data expressions (including DWARF FDEs) use
    // the field start. VAX ELF PC-relative relocations instead subtract the
    // field end. Instruction fixups already use that architectural contract.
    if ((Kind == FK_Data_1 || Kind == FK_Data_2 || Kind == FK_Data_4) &&
        (Fixup.isPCRel() || Target.getSubSym()))
      RelocTarget.setConstant(Target.getConstant() + NumBytes);
    Asm->getWriter().recordRelocation(F, Fixup, RelocTarget, Value);
  }
  assert(Fixup.getOffset() + NumBytes <= F.getSize() && "Invalid fixup offset");
  // MCAssembler already advances Data to the fixup field. Adding the offset
  // again corrupts following bytes (including CIE pointers in .eh_frame).
  if (!Value)
    return;
  uint64_t CurVal = 0;
  for (unsigned i = 0; i != NumBytes; ++i)
    CurVal |= uint64_t(Data[i]) << (i * 8);
  uint64_t Mask = (NumBytes >= 8) ? ~0ULL : ((1ULL << (NumBytes * 8)) - 1);
  CurVal |= Value & Mask;
  for (unsigned i = 0; i != NumBytes; ++i)
    Data[i] = uint8_t((CurVal >> (i * 8)) & 0xff);
}

std::unique_ptr<MCObjectTargetWriter>
VAXAsmBackend::createObjectTargetWriter() const {
  return createVAXELFObjectWriter(MCELFObjectTargetWriter::getOSABI(OSType));
}

MCFixupKindInfo VAXAsmBackend::getFixupKindInfo(MCFixupKind Kind) const {
  static const MCFixupKindInfo Infos[VAX::NumTargetFixupKinds] = {
      // This table *must* be in same the order of fixup_* kinds in
      // VAXFixupKinds.h: name, offset, bits, flags.
      {"FIXUP_VAX_NONE", 0, 32, 0},  {"FIXUP_VAX_32", 0, 32, 0},
      {"FIXUP_VAX_16", 0, 16, 0},    {"FIXUP_VAX_8", 0, 8, 0},
      {"FIXUP_VAX_PC32", 0, 32, 0},  {"FIXUP_VAX_PC16", 0, 16, 0},
      {"FIXUP_VAX_PC8", 0, 8, 0},    {"FIXUP_VAX_GOT32", 0, 32, 0},
      {"FIXUP_VAX_PLT32", 0, 32, 0},
      {"FIXUP_VAX_TPREL32", 0, 32, 0},
      {"FIXUP_VAX_GOTTPREL32", 0, 32, 0},
      {"FIXUP_VAX_TLSGD32", 0, 32, 0},
  };

  if (Kind < FirstTargetFixupKind)
    return MCAsmBackend::getFixupKindInfo(Kind);

  assert(unsigned(Kind - FirstTargetFixupKind) < VAX::NumTargetFixupKinds &&
         "Invalid kind!");
  return Infos[Kind - FirstTargetFixupKind];
}

} // namespace

MCAsmBackend *llvm::createVAXAsmBackend(const Target &T,
                                        const MCSubtargetInfo &STI,
                                        const MCRegisterInfo & /*MRI*/,
                                        const MCTargetOptions & /*Options*/) {
  const Triple &TT = STI.getTargetTriple();
  if (!TT.isOSBinFormatELF())
    llvm_unreachable("OS not supported");

  return new VAXAsmBackend(T, TT.getOS());
}
