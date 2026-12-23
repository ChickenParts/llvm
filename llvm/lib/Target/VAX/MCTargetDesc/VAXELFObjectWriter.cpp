//===-- VAXELFObjectWriter.cpp - VAX ELF Writer -----------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "MCTargetDesc/VAXFixupKinds.h"
#include "MCTargetDesc/VAXMCExpr.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/BinaryFormat/ELF.h"
#include "llvm/MC/MCELFObjectWriter.h"
#include "llvm/MC/MCObjectWriter.h"
#include "llvm/MC/MCSymbolELF.h"
#include "llvm/MC/MCValue.h"
#include "llvm/Support/ErrorHandling.h"

using namespace llvm;

namespace {

class VAXELFObjectWriter : public MCELFObjectTargetWriter {
public:
  explicit VAXELFObjectWriter(uint8_t OSABI);

  ~VAXELFObjectWriter() override = default;

protected:
  unsigned getRelocType(const MCFixup &, const MCValue &,
                        bool IsPCRel) const override;
};

} // end anonymous namespace

VAXELFObjectWriter::VAXELFObjectWriter(uint8_t OSABI)
    : MCELFObjectTargetWriter(/*Is64Bit_=*/false, OSABI, ELF::EM_VAX,
                              /*HasRelocationAddend_=*/true) {}

unsigned VAXELFObjectWriter::getRelocType(const MCFixup &Fixup,
                                          const MCValue &Target, bool IsPCRel) const {
  unsigned Kind = static_cast<unsigned>(Fixup.getKind());
  unsigned Spec = Target.getSpecifier();
  bool TLS = Kind == VAX::FIXUP_VAX_TPREL32 ||
             Kind == VAX::FIXUP_VAX_GOTTPREL32 ||
             Kind == VAX::FIXUP_VAX_TLSGD32 ||
             Spec == VAXMCExpr::S_TPREL32 || Spec == VAXMCExpr::S_GOTTPREL32 ||
             Spec == VAXMCExpr::S_TLSGD32 || Spec == VAXMCExpr::S_DTPMOD32 ||
             Spec == VAXMCExpr::S_DTPREL32;
  if (TLS) {
    if (const auto *Sym = Target.getAddSym())
      static_cast<const MCSymbolELF *>(Sym)->setType(ELF::STT_TLS);
    if (Kind == FK_Data_1 || Kind == FK_Data_2) {
      reportError(Fixup.getLoc(), "VAX TLS relocations require a longword field");
      return ELF::R_VAX_NONE;
    }
    if (Kind == FK_Data_4 && (Spec == VAXMCExpr::S_GOTTPREL32 ||
                             Spec == VAXMCExpr::S_TLSGD32)) {
      reportError(Fixup.getLoc(),
                  "VAX TLS GOT relocations require a PC-relative operand");
      return ELF::R_VAX_NONE;
    }
  }
  switch (Kind) {
  default:
    break;
  case VAX::FIXUP_VAX_NONE:
    return ELF::R_VAX_NONE;
  case VAX::FIXUP_VAX_PC8:
    return ELF::R_VAX_PC8;
  case VAX::FIXUP_VAX_GOT32:
    return ELF::R_VAX_GOT32;
  case VAX::FIXUP_VAX_PLT32:
    return ELF::R_VAX_PLT32;
  case VAX::FIXUP_VAX_TPREL32:
    return ELF::R_VAX_TPREL32;
  case VAX::FIXUP_VAX_GOTTPREL32:
    return ELF::R_VAX_GOTTPREL32;
  case VAX::FIXUP_VAX_TLSGD32:
    return ELF::R_VAX_TLSGD32;
  case VAX::FIXUP_VAX_PC16:
    return ELF::R_VAX_PC16;
  case VAX::FIXUP_VAX_PC32:
    return ELF::R_VAX_PC32;
  case VAX::FIXUP_VAX_8:
    return ELF::R_VAX_8;
  case VAX::FIXUP_VAX_16:
    return ELF::R_VAX_16;
  case VAX::FIXUP_VAX_32:
    return ELF::R_VAX_32;
  case FK_Data_1:
    return IsPCRel ? ELF::R_VAX_PC8 : ELF::R_VAX_8;
  case FK_Data_2:
    return IsPCRel ? ELF::R_VAX_PC16 : ELF::R_VAX_16;
  case FK_Data_4:
    if (Target.getSpecifier() == VAXMCExpr::S_TPREL32)
      return ELF::R_VAX_TPREL32;
    if (Target.getSpecifier() == VAXMCExpr::S_DTPMOD32)
      return ELF::R_VAX_DTPMOD32;
    if (Target.getSpecifier() == VAXMCExpr::S_DTPREL32)
      return ELF::R_VAX_DTPREL32;
    return IsPCRel ? ELF::R_VAX_PC32 : ELF::R_VAX_32;
  }
  llvm_unreachable("Invalid VAX fixup kind!");
}

namespace llvm {
std::unique_ptr<MCObjectTargetWriter>
createVAXELFObjectWriter(uint8_t OSABI) {
  return std::make_unique<VAXELFObjectWriter>(OSABI);
}
} // namespace llvm
